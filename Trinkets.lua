local ADDON, ns = ...

--[[
  Situational trinket reminders (Trinkets tab).
  An icon pops up when an enabled trinket from ns.TRINKETS is in your bags and its situation
  applies (mounted, a kind of area, a battleground). Clicking it equips the trinket in the
  situation's slot (or the default slot; a locked slot is never used). When the situation ends, a "back" icon offers to put the old trinket back.
  Same look and size as the buff reminders, but its own row, mover and position.
]]

local MAX_BUTTONS = 6
local SLOTS = { 13, 14 }
local buttons = {}
local shown = 0
local lastSeen = {} -- [slot] = itemID worn at the previous update, to notice swaps

---------------------------------------------------------------------------
-- Settings helpers
---------------------------------------------------------------------------
function ns.IsTrinketEnabled(key)
    local v = ns.db.trinkets.show[key]
    if v == nil then
        for _, e in ipairs(ns.TRINKETS) do
            if e.key == key then return e.default and true or false end
        end
        return false
    end
    return v
end

function ns.SetTrinketEnabled(key, enabled)
    ns.db.trinkets.show[key] = enabled and true or false
    ns.RequestBuffUpdate()
end

local function TargetSlotSetting()
    return ns.db.trinkets.slot == 14 and 14 or 13
end

-- The slot a situation wants: its own choice, or the default slot
function ns.TrinketCatSlot(cat)
    local v = cat and ns.db.trinkets.catSlot[cat]
    return (v == 13 or v == 14) and v or nil
end
function ns.SetTrinketCatSlot(cat, slot)
    ns.db.trinkets.catSlot[cat] = (slot == 13 or slot == 14) and slot or nil
    ns.RequestBuffUpdate()
end
function ns.TrinketWantedSlot(entry)
    return ns.TrinketCatSlot(entry.cat) or TargetSlotSetting()
end

-- A locked slot is never swapped (your main raid or PvP trinket stays put)
function ns.IsTrinketSlotLocked(slot)
    return ns.db.trinkets.lock[slot] == true
end
function ns.SetTrinketSlotLocked(slot, locked)
    ns.db.trinkets.lock[slot] = locked and true or nil
    ns.RequestBuffUpdate()
end

function ns.TrinketSlotLabel(slot)
    return slot == 14 and "Trinket slot 2 (bottom)" or "Trinket slot 1 (top)"
end

---------------------------------------------------------------------------
-- Where am I? Zone, subzone and instance names checked against ns.TRINKET_AREAS
---------------------------------------------------------------------------
local areaSets
local function AreaSets()
    if not areaSets then
        areaSets = {}
        for key, list in pairs(ns.TRINKET_AREAS) do
            local set = {}
            for _, name in ipairs(list) do set[name:lower()] = true end
            areaSets[key] = set
        end
    end
    return areaSets
end

local function PlaceNames()
    local names = {}
    for _, fn in ipairs({ GetRealZoneText, GetZoneText, GetSubZoneText, GetMinimapZoneText }) do
        local ok, n = pcall(fn)
        if ok and type(n) == "string" and n ~= "" then names[n:lower()] = true end
    end
    local instanceType
    if GetInstanceInfo then
        local ok, n, t = pcall(GetInstanceInfo)
        if ok then
            if type(n) == "string" and n ~= "" then names[n:lower()] = true end
            instanceType = t
        end
    end
    return names, instanceType
end

local function IsMountedNow()
    if UnitOnTaxi and UnitOnTaxi("player") then return false end -- a flight path isn't your mount
    return IsMounted and IsMounted() and true or false
end

local function CurrentContext()
    local names, instanceType = PlaceNames()
    local areas = {}
    for key, set in pairs(AreaSets()) do
        for n in pairs(names) do
            if set[n] then areas[key] = true break end
        end
    end
    local pvp = instanceType == "pvp"
    if not pvp and C_PvP and C_PvP.IsBattleground then
        local ok, v = pcall(C_PvP.IsBattleground)
        pvp = ok and v and true or false
    end
    return { areas = areas, pvp = pvp, mounted = IsMountedNow(), names = names }
end

local function Applies(entry, ctx)
    if entry.mounted and not ctx.mounted then return false, "not mounted" end
    if entry.pvp and not ctx.pvp then return false, "not in a battleground" end
    if entry.areas then
        for _, a in ipairs(entry.areas) do
            if ctx.areas[a] then return true end
        end
        return false, "not in the right area"
    end
    return true
end

---------------------------------------------------------------------------
-- Items: which trinket entry an item belongs to, and what's in the bags
---------------------------------------------------------------------------
local function ItemName(id)
    return id and C_Item.GetItemNameByID(id)
end

local function IsEntryItem(entry, itemID)
    if not itemID then return false end
    for _, id in ipairs(entry.items or {}) do
        if id == itemID then return true end
    end
    if entry.names then
        local name = ItemName(itemID)
        for _, n in ipairs(entry.names) do
            if name == n then return true end
        end
    end
    return false
end

local function EntryForItem(itemID)
    if not itemID then return nil end
    for _, e in ipairs(ns.TRINKETS) do
        if IsEntryItem(e, itemID) then return e end
    end
end
ns.TrinketEntryForItem = EntryForItem

-- Set of itemIDs in the bags (not counting what's worn)
local function BagItems()
    local set = {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then set[info.itemID] = true end
        end
    end
    return set
end

-- The best item of an entry that's in the bags (items are listed best rank first)
local function FindInBags(entry, bag)
    for _, id in ipairs(entry.items or {}) do
        if bag[id] then return id end
    end
    if entry.names then
        for id in pairs(bag) do
            if IsEntryItem(entry, id) then return id end
        end
    end
end

local function CharStore()
    local chars = ns.root.chars
    chars[ns.charKey] = chars[ns.charKey] or {}
    return chars[ns.charKey]
end

local function SwapStore()
    local c = CharStore()
    c.trinketSwap = c.trinketSwap or {}
    return c.trinketSwap
end

-- The last normal (not situational) trinket worn in each slot, saved per character (1.1.0).
-- Lets the "back" icon work after a reload or relog, or when the swap happened before we saw it.
local function LastNormalStore()
    local c = CharStore()
    c.trinketLast = c.trinketLast or {}
    return c.trinketLast
end

-- Notice when a situational trinket replaced a normal one, to offer swapping back later
local function TrackSwaps(ctx)
    local store, last = SwapStore(), LastNormalStore()
    for _, s in ipairs(SLOTS) do
        local cur = ctx.eq[s]
        if cur and not ctx.eqEntry[s] then last[s] = cur end -- a normal trinket is worn: remember it
        if not ctx.eqEntry[s] then
            store[s] = nil -- a normal trinket (or nothing) is worn: nothing to swap back
        elseif lastSeen[s] and lastSeen[s] ~= cur and not EntryForItem(lastSeen[s]) then
            store[s] = lastSeen[s]
        end
        lastSeen[s] = cur
    end
    return store
end

local function EquipMacro(slot, itemID)
    return "/equipslot " .. slot .. " " .. (ItemName(itemID) or ("item:" .. itemID))
end

---------------------------------------------------------------------------
-- What to show
---------------------------------------------------------------------------
-- Returns the list of icons to show, plus a reason per trinket key (for /fbp debug)
local function ComputeNeeds()
    local ctx = CurrentContext()
    ctx.bag = BagItems()
    ctx.eq, ctx.eqEntry = {}, {}
    for _, s in ipairs(SLOTS) do
        ctx.eq[s] = GetInventoryItemID("player", s)
        ctx.eqEntry[s] = EntryForItem(ctx.eq[s])
    end
    local store = TrackSwaps(ctx)

    local needs, reasons, claimed = {}, {}, {}
    local function WornSlot(entry)
        for _, s in ipairs(SLOTS) do
            if ctx.eqEntry[s] == entry then return s end
        end
    end
    -- A slot is busy when it holds a situational trinket that helps right now
    local function Busy(s)
        if claimed[s] or ns.IsTrinketSlotLocked(s) then return true end
        local e = ctx.eqEntry[s]
        return e ~= nil and ns.IsTrinketEnabled(e.key) and (Applies(e, ctx))
    end
    local function PickSlot(entry)
        if entry.group then -- replace a weaker trinket of the same group if one is worn
            for _, s in ipairs(SLOTS) do
                local e = ctx.eqEntry[s]
                if e and e ~= entry and e.group == entry.group and not claimed[s] and not ns.IsTrinketSlotLocked(s) then return s end
            end
        end
        local want = ns.TrinketWantedSlot(entry)
        local other = want == 13 and 14 or 13
        if not Busy(want) then return want end
        if not Busy(other) then return other end
    end

    local groupDone = {}
    for _, entry in ipairs(ns.TRINKETS) do
        local reason
        if not ns.IsTrinketEnabled(entry.key) then
            reason = "off"
        elseif WornSlot(entry) then
            reason = "equipped"
            if entry.group and Applies(entry, ctx) then groupDone[entry.group] = true end
        else
            local ok, why = Applies(entry, ctx)
            local itemID = FindInBags(entry, ctx.bag)
            if not ok then
                reason = why
            elseif not itemID then
                reason = "not in bags"
            elseif entry.group and groupDone[entry.group] then
                reason = "a better one of its kind is equipped or shown"
            else
                local slot = PickSlot(entry)
                if not slot then
                    local l13, l14 = ns.IsTrinketSlotLocked(13), ns.IsTrinketSlotLocked(14)
                    reason = (l13 and l14) and "both trinket slots are locked"
                        or (l13 or l14) and "the free slot is locked and the other already holds a trinket for a situation"
                        or "both trinket slots already hold trinkets for this situation"
                else
                    claimed[slot] = true
                    if entry.group then groupDone[entry.group] = true end
                    needs[#needs + 1] = {
                        itemID = itemID,
                        macro = EquipMacro(slot, itemID),
                        texture = C_Item.GetItemIconByID(itemID) or 134400,
                        tip = "Click to equip in " .. ns.TrinketSlotLabel(slot):lower() .. ".",
                        slot = slot,
                        key = entry.key,
                        mountedOnly = entry.mounted or nil, -- shown by the game only while mounted (1.8.4)
                    }
                    reason = "SHOW (slot " .. slot .. ")"
                end
            end
        end
        reasons[entry.key] = reason
    end

    -- Swap back: a situational trinket is worn where it doesn't help (the situation is over, or
    -- it was never on). Offer the trinket it replaced, else the last normal one worn in that slot.
    if ns.db.trinkets.swapBack then
        local last = LastNormalStore()
        for _, s in ipairs(SLOTS) do
            local e = ctx.eqEntry[s]
            local back = store[s]
            if not (back and ctx.bag[back]) then back = last[s] end
            if e and back and not claimed[s] and ctx.bag[back] and not Applies(e, ctx) then
                claimed[s] = true
                needs[#needs + 1] = {
                    itemID = back,
                    macro = EquipMacro(s, back),
                    texture = C_Item.GetItemIconByID(back) or 134400,
                    label = "|cff55ff55back|r",
                    tip = tostring(ItemName(ctx.eq[s]) or ns.TrinketName(e) or "Your situational trinket") .. " doesn't help here.\nClick to put "
                        .. tostring(ItemName(back) or "your usual trinket") .. " back in " .. ns.TrinketSlotLabel(s):lower() .. ".",
                    slot = s,
                    swapBack = true,
                }
                reasons["back" .. s] = "SHOW swap back to " .. tostring(ItemName(back) or back)
            end
        end
    end
    return needs, reasons, ctx
end

---------------------------------------------------------------------------
-- Buttons, layout, preview
---------------------------------------------------------------------------
local preview

function ns.LayoutTrinkets()
    if InCombatLockdown() or not ns.trinketAnchor then return end
    local size, gap, grow = ns.IconSize("trinkets"), ns.db.spacing, ns.Grow("trinkets")
    local count = math.max(shown, 1)
    ns.trinketAnchor:SetSize(ns.ClusterDims(count, size, gap, grow))
    for i, b in ipairs(buttons) do
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint("CENTER", ns.trinketAnchor, "CENTER", ns.ClusterOffset(i, count, size, gap, grow))
    end
    -- While unlocked with nothing to show, an empty trinket slot marks the spot
    if not preview then
        preview = ns.trinketAnchor:CreateTexture(nil, "ARTWORK")
    end
    preview:ClearAllPoints()
    preview:SetPoint("CENTER", ns.trinketAnchor, "CENTER", ns.ClusterOffset(1, count, size, gap, grow))
    preview:SetTexture(ns.TRINKET_SLOT_ICON)
    preview:SetSize(size, size)
    preview:SetShown(ns.unlocked and shown == 0 and ns.db.trinkets.enabled and true or false)
end

function ns.UpdateTrinkets()
    if InCombatLockdown() or not ns.db or not ns.trinketAnchor then return end
    local needs = {}
    if ns.db.trinkets.enabled and not UnitIsDeadOrGhost("player") then
        needs = ComputeNeeds()
    end
    shown = math.min(#needs, MAX_BUTTONS)
    for i, b in ipairs(buttons) do
        -- A mounted trinket's icon (Desert Rose, Carrot on a Stick) is shown by the game only while you're
        -- mounted (1.8.4): its own state driver acts at once, even in combat. Our update can't touch secure
        -- buttons in combat, so after being dismounted in a fight the icon was still set up when combat
        -- ended, and flashed until this update ran. Other icons, and unused buttons, have no driver.
        if i <= shown then
            ns.ApplyReminderButton(b, needs[i])
            if needs[i].mountedOnly then
                RegisterStateDriver(b, "visibility", "[nomounted] hide; show")
            else
                UnregisterStateDriver(b, "visibility")
                b:Show()
            end
        else
            UnregisterStateDriver(b, "visibility")
            b:Hide()
        end
    end
    ns.LayoutTrinkets()
end

function ns.DescribeTrinkets()
    local ok, _, reasons, ctx = pcall(ComputeNeeds)
    if not ok then return { "error: " .. tostring(_) } end
    local areas = {}
    for a in pairs(ctx.areas) do areas[#areas + 1] = a end
    table.sort(areas)
    local lines = {
        ("trinkets: %s | slot %d%s | mounted %s | battleground %s | areas: %s"):format(
            ns.db.trinkets.enabled and "on" or "off", TargetSlotSetting(),
            (ns.IsTrinketSlotLocked(13) and " | slot 13 locked" or "") .. (ns.IsTrinketSlotLocked(14) and " | slot 14 locked" or ""),
            tostring(ctx.mounted), tostring(ctx.pvp), #areas > 0 and table.concat(areas, ", ") or "none"),
    }
    local own = {}
    for _, c in ipairs(ns.TRINKET_CATEGORIES or {}) do
        if ns.TrinketCatSlot(c.key) then own[#own + 1] = c.key .. "=" .. ns.TrinketCatSlot(c.key) end
    end
    if #own > 0 then lines[#lines + 1] = "  situation slots: " .. table.concat(own, ", ") end
    for _, e in ipairs(ns.TRINKETS) do
        if ns.IsTrinketEnabled(e.key) then
            lines[#lines + 1] = "  trinket " .. e.key .. " - " .. tostring(reasons[e.key])
        end
    end
    for _, s in ipairs(SLOTS) do
        if reasons["back" .. s] then lines[#lines + 1] = "  " .. reasons["back" .. s] end
    end
    return lines
end

-- For the options: "Equipped", "In bags" or ""
function ns.TrinketStatus(entry)
    for _, s in ipairs(SLOTS) do
        if IsEntryItem(entry, GetInventoryItemID("player", s)) then return "|cff55ff55Equipped|r" end
    end
    if FindInBags(entry, BagItems()) then return "|cffffd100In bags|r" end
    return ""
end

function ns.TrinketIcon(entry)
    for _, id in ipairs(entry.items or {}) do
        local icon = C_Item.GetItemIconByID(id)
        if icon then return icon end
    end
    return 134400
end

function ns.TrinketName(entry)
    return (entry.items and entry.items[1] and ItemName(entry.items[1])) or entry.label
end

function ns.InitTrinkets()
    for i = 1, MAX_BUTTONS do
        buttons[i] = ns.CreateReminderButton("ForeverBuffsAndProcsTrinketButton" .. i, ns.trinketAnchor)
    end
    ns.trinketButtons = buttons
    ns.RunOutOfCombat("trinketdriver", function()
        -- Trinkets can't be swapped in combat. Not hidden while mounted: mount trinkets need it.
        RegisterStateDriver(ns.trinketAnchor, "visibility", "[combat][@player,dead] hide; show")
    end)
end
