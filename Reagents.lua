local ADDON, ns = ...

--[[
  Supplies (Supplies tab; the code and settings still say "reagents"): their own cluster of
  information-only icons, with its own mover. Shows durability, ammo, soul shards, poison supply
  and class reagents (ns.REAGENTS) when you're low, then any items tracked by ID (Supplies > Items, 1.8.2),
  or always with "Always show counts". Plain (not secure) buttons, so the cluster can stay
  visible in combat if that option is on: item counts aren't hidden from addons in combat.
  Restocking at vendors: off by default. Buys up to each reagent's "Keep" amount, never more
  than the gold limit per visit, never items that cost anything but gold.
]]

local MAX_BUTTONS = 12
local buttons = {}
local shown = 0

---------------------------------------------------------------------------
-- Settings helpers
---------------------------------------------------------------------------
local function R() return ns.db.reagents end

function ns.IsReagentEnabled(key)
    local v = R().show[key]
    if v == nil then return true end
    return v
end

function ns.SetReagentEnabled(key, on)
    R().show[key] = on and true or false
    ns.RequestBuffUpdate()
end

function ns.ReagentWarn(entry) return R().warn[entry.key] or entry.warn end
function ns.ReagentKeep(entry) return R().keep[entry.key] or entry.keep end

-- Which item this reagent means for you right now, or nil when you know none of its spells
function ns.ReagentItem(entry)
    local known = ns.known or ns.ScanSpellbook()
    for _, c in ipairs(entry.choices) do
        local name = ns.SpellName(c.spell)
        local k = name and known[name]
        if k and (not c.minRank or (k.rank or 0) >= c.minRank) then return c.item end
    end
end

---------------------------------------------------------------------------
-- Items tracked by ID (1.8.2): any item, e.g. Packets of Tharlendris Seeds or Un'Goro Soil.
-- reagents.custom = { { id, warn, keep }, ... } in the profile, in the order added.
---------------------------------------------------------------------------
ns.MAX_CUSTOM_SUPPLIES = 6
ns.CUSTOM_SUPPLY_WARN = 5  -- warn below, when added
ns.CUSTOM_SUPPLY_KEEP = 0  -- restock target, when added (0 = never buy it: set it on the Items sub-tab)

function ns.CustomSupplies()
    R().custom = R().custom or {}
    return R().custom
end

function ns.CustomSupplyName(id)
    return C_Item.GetItemNameByID(id) or ("item " .. id)
end

-- Returns true, or false and the reason (shown in red under the ID box)
function ns.AddCustomSupply(id)
    id = tonumber(id)
    if not id or id <= 0 or id % 1 ~= 0 then return false, "Type an item ID (a number)." end
    local list = ns.CustomSupplies()
    for _, c in ipairs(list) do if c.id == id then return false, "Already tracked." end end
    if #list >= ns.MAX_CUSTOM_SUPPLIES then return false, "The list is full (" .. ns.MAX_CUSTOM_SUPPLIES .. ")." end
    -- GetItemInfoInstant knows every item in the client's data, loaded or not: nil = no such item
    if C_Item.GetItemInfoInstant then
        local ok, known = pcall(C_Item.GetItemInfoInstant, id)
        if ok and not known then return false, "No item with ID " .. id .. "." end
    end
    if not C_Item.GetItemNameByID(id) and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, id) -- the name arrives a moment later
    end
    list[#list + 1] = { id = id, warn = ns.CUSTOM_SUPPLY_WARN, keep = ns.CUSTOM_SUPPLY_KEEP }
    ns.RequestBuffUpdate()
    return true
end

function ns.RemoveCustomSupply(index)
    table.remove(ns.CustomSupplies(), index)
    ns.RequestBuffUpdate()
end

---------------------------------------------------------------------------
-- Durability
---------------------------------------------------------------------------
local SLOT_NAMES = { [1] = "Head", [3] = "Shoulders", [5] = "Chest", [6] = "Waist", [7] = "Legs", [8] = "Feet",
    [9] = "Wrists", [10] = "Hands", [16] = "Main hand", [17] = "Off hand", [18] = "Ranged" }

-- Lowest % of your equipped items, and the items below the threshold (worst first)
function ns.DurabilityState()
    local lowest, worn = nil, {}
    local threshold = ns.db.durability.threshold
    for _, slot in ipairs(ns.DURABILITY_SLOTS) do
        local ok, cur, max = pcall(GetInventoryItemDurability, slot)
        if ok and type(cur) == "number" and type(max) == "number" and max > 0
            and not ns.IsSecret(cur) and not ns.IsSecret(max) then
            local pct = math.floor(cur / max * 100)
            if not lowest or pct < lowest then lowest = pct end
            if pct < threshold then
                local id = GetInventoryItemID("player", slot)
                worn[#worn + 1] = { slot = slot, pct = pct,
                    name = (id and C_Item.GetItemNameByID(id)) or SLOT_NAMES[slot] or ("slot " .. slot) }
            end
        end
    end
    table.sort(worn, function(a, b) return a.pct < b.pct end)
    return lowest, worn
end

-- 1.8.4: yellow at 50% or less, red at 25% or less (the icon's glow and the numbers)
ns.DURABILITY_YELLOW, ns.DURABILITY_RED = 50, 25
local function PctColor(pct)
    if pct <= 0 then return "|cffff2020" end
    if pct <= ns.DURABILITY_RED then return "|cffff4040" end
    if pct <= ns.DURABILITY_YELLOW or pct < ns.db.durability.threshold then return "|cffffd100" end
    return "|cffffffff"
end

local function DurabilityNeed(always)
    local d = ns.db.durability
    if not d.enabled then return nil, "off" end
    local lowest, worn = ns.DurabilityState()
    if not lowest then return nil, "nothing that wears out" end
    if #worn == 0 and not always then return nil, lowest .. "% (ok)" end
    local lines = {}
    for _, w in ipairs(worn) do
        lines[#lines + 1] = PctColor(w.pct) .. w.name .. " " .. (w.pct <= 0 and "BROKEN" or (w.pct .. "%")) .. "|r"
    end
    return {
        info = true, texture = ns.REPAIR_ICON,
        alert = (lowest <= ns.DURABILITY_RED and "red") or (lowest <= ns.DURABILITY_YELLOW and "yellow") or nil,
        critical = lowest <= ns.DURABILITY_RED,
        center = PctColor(lowest) .. lowest .. "%|r",
        tip = #lines > 0 and ("Needs repair:\n" .. table.concat(lines, "\n")) or ("Lowest item: " .. lowest .. "%"),
    }, lowest .. "%" .. (#worn > 0 and (" (" .. #worn .. " below " .. d.threshold .. "%)") or "")
end

-- One warning on screen (and in chat, with the warning sound) when worn gear meets a group moment
function ns.DurabilityWarning(reason)
    local d = ns.db.durability
    if not d.enabled then return false end
    local lowest, worn = ns.DurabilityState()
    if not lowest or #worn == 0 then return false end
    local text = ("Your gear is at %d%% (%s). Repair %s!"):format(lowest, worn[1].name,
        reason == "party" and "before the dungeon" or "before the pull")
    if RaidNotice_AddMessage and RaidWarningFrame then
        RaidNotice_AddMessage(RaidWarningFrame, text, ChatTypeInfo and ChatTypeInfo.RAID_WARNING or { r = 1, g = 0.3, b = 0.1 })
    elseif UIErrorsFrame then
        UIErrorsFrame:AddMessage(text, 1, 0.3, 0.1)
    end
    ns.Print(text)
    if ns.db.warn.sound then PlaySoundFile(ns.WARN_SOUND, "Master") end
    return true
end

local lastInstance, lastPartySize = nil, 0
local function OnPlaceChanged()
    local inInstance, kind = false, nil
    if IsInInstance then inInstance, kind = IsInInstance() end
    local here = (inInstance and (kind == "party" or kind == "raid")) and (GetInstanceInfo and select(1, GetInstanceInfo()) or kind) or nil
    if here and here ~= lastInstance and ns.db.durability.instanceWarn then ns.DurabilityWarning("instance") end
    lastInstance = here
end

local function OnRosterChanged()
    local inRaid = IsInRaid and IsInRaid()
    local size = (not inRaid and IsInGroup and IsInGroup() and GetNumGroupMembers) and GetNumGroupMembers() or 0
    if size >= 5 and lastPartySize < 5 and ns.db.durability.partyWarn then ns.DurabilityWarning("party") end
    lastPartySize = size
end

function ns.AutoRepair()
    local d = ns.db.durability
    if not d.autoRepair or InCombatLockdown() or not (CanMerchantRepair and CanMerchantRepair()) then return false end
    local cost, canRepair = GetRepairAllCost()
    if not canRepair or not cost or cost <= 0 then return false end
    if GetMoney() < cost then
        ns.Print("Not enough gold to repair everything (" .. (GetCoinTextureString and GetCoinTextureString(cost) or cost) .. ").")
        return false
    end
    RepairAllItems()
    ns.Print("Repaired everything for " .. (GetCoinTextureString and GetCoinTextureString(cost) or (cost .. "c")) .. ".")
    return true
end

---------------------------------------------------------------------------
-- What to show
---------------------------------------------------------------------------
local function ComputeReagentNeeds()
    local needs, debug = {}, {}
    local always = R().alwaysShow
    local okD, dur, durWhy = pcall(DurabilityNeed, always)
    if okD and dur then needs[#needs + 1] = dur end
    debug[#debug + 1] = "durability - " .. tostring(durWhy)
    -- Counters that used to sit in the buff row (Buffs.lua)
    local okA, ammo, ammoWhy = pcall(ns.AmmoNeed, always)
    if okA and ammo then needs[#needs + 1] = ammo end
    debug[#debug + 1] = "ammo - " .. tostring(ammoWhy)
    local okS, shard, shardWhy = pcall(ns.ShardNeed, always)
    if okS and shard then needs[#needs + 1] = shard end
    if ns.playerClass == "WARLOCK" then debug[#debug + 1] = "soul shards - " .. tostring(shardWhy) end
    local okP, supply = pcall(ns.PoisonSupplyNeeds, ns.missingPoisons or {}, always)
    if okP then for _, n in ipairs(supply) do needs[#needs + 1] = n end end

    for _, e in ipairs(ns.REAGENTS[ns.playerClass] or {}) do
        local why
        if not ns.IsReagentEnabled(e.key) then
            why = "off"
        else
            local item = ns.ReagentItem(e)
            if not item then
                why = "spell not known"
            else
                local count = C_Item.GetItemCount(item)
                local warn = ns.ReagentWarn(e)
                local low = count < warn
                if low or always then
                    needs[#needs + 1] = {
                        info = true, itemID = item, count = count, countOk = not low,
                        texture = C_Item.GetItemIconByID(item) or 134400,
                        tip = ("%d left for %s. Warn below %d."):format(count, e.note, warn),
                    }
                end
                why = ("%d (warn below %d)%s"):format(count, warn, low and " LOW" or "")
            end
        end
        debug[#debug + 1] = e.key .. " - " .. why
    end

    -- Items tracked by ID (any class)
    for _, c in ipairs(ns.CustomSupplies()) do
        local count = C_Item.GetItemCount(c.id)
        local warn = c.warn or ns.CUSTOM_SUPPLY_WARN
        local low = count < warn
        local name = ns.CustomSupplyName(c.id)
        if low or always then
            needs[#needs + 1] = {
                info = true, itemID = c.id, count = count, countOk = not low,
                texture = C_Item.GetItemIconByID(c.id) or 134400,
                tip = ("%d %s left. Warn below %d."):format(count, name, warn),
            }
        end
        debug[#debug + 1] = ("item %d (%s) - %d (warn below %d)%s"):format(c.id, name, count, warn, low and " LOW" or "")
    end
    return needs, debug
end

---------------------------------------------------------------------------
-- Cluster: buttons, layout, visibility
---------------------------------------------------------------------------
local preview

function ns.LayoutReagents()
    if not ns.reagentAnchor then return end
    local size, gap, grow = ns.IconSize("reagents"), ns.db.spacing, ns.Grow("reagents")
    local count = math.max(shown, 1)
    ns.reagentAnchor:SetSize(ns.ClusterDims(count, size, gap, grow))
    for i, b in ipairs(buttons) do
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint("CENTER", ns.reagentAnchor, "CENTER", ns.ClusterOffset(i, count, size, gap, grow))
    end
    if not preview then
        preview = ns.reagentAnchor:CreateTexture(nil, "ARTWORK")
        preview:SetTexture(134400)
    end
    preview:ClearAllPoints()
    preview:SetPoint("CENTER", ns.reagentAnchor, "CENTER", ns.ClusterOffset(1, count, size, gap, grow))
    preview:SetSize(size, size)
    preview:SetShown(ns.unlocked and shown == 0 and R().enabled and true or false)
end

function ns.UpdateReagents()
    if not ns.db or not ns.reagentAnchor then return end
    local visible = R().enabled and not UnitIsDeadOrGhost("player")
        and (R().inCombat or not InCombatLockdown())
    local needs = visible and ComputeReagentNeeds() or {}
    ns.reagentAnchor:SetShown((visible or ns.unlocked) and true or false)
    shown = math.min(#needs, MAX_BUTTONS)
    for i, b in ipairs(buttons) do
        if i <= shown then
            ns.ApplyReminderButton(b, needs[i])
            if needs[i].countOk then b.count:SetTextColor(1, 1, 1) end -- plenty: white, low: gold, none: red
            -- Only durability glows (1.8.4): yellow at 50%, red at 25%. No red for none left (count in red).
            ns.SetIconAlert(b, needs[i].alert)
        else
            b:Hide()
        end
    end
    ns.LayoutReagents()
end

function ns.DescribeReagents()
    local ok, _, debug = pcall(ComputeReagentNeeds)
    if not ok then return { "reagents error: " .. tostring(_) } end
    local lines = { ("supplies: %s%s%s"):format(R().enabled and "on" or "off", R().alwaysShow and ", always show" or "",
        R().restock and (", restock up to " .. R().maxSpend .. "g") or "") }
    for _, l in ipairs(debug) do lines[#lines + 1] = "  supply " .. l end
    return lines
end

---------------------------------------------------------------------------
-- Restocking at vendors (off by default)
---------------------------------------------------------------------------
local function Money(copper)
    if GetCoinTextureString then return GetCoinTextureString(copper) end
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    return (g > 0 and (g .. "g ") or "") .. ((g > 0 or s > 0) and (s .. "s ") or "") .. c .. "c"
end

local function MerchantInfo(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(i)
        if info then return info.price, info.stackCount, info.numAvailable, info.hasExtendedCost end
    end
    local _, _, price, quantity, numAvailable, _, _, extendedCost = GetMerchantItemInfo(i)
    return price, quantity, numAvailable, extendedCost
end

-- Returns a list of "Bought ..." lines (also printed)
function ns.RestockReagents()
    if not R().restock or InCombatLockdown() then return {} end
    local wanted = {}
    for _, e in ipairs(ns.REAGENTS[ns.playerClass] or {}) do
        if ns.IsReagentEnabled(e.key) then
            local item, keep = ns.ReagentItem(e), ns.ReagentKeep(e)
            if item and keep > 0 then
                local have = C_Item.GetItemCount(item)
                if have < keep then wanted[item] = { need = keep - have, label = e.label } end
            end
        end
    end
    for _, c in ipairs(ns.CustomSupplies()) do
        local keep = c.keep or 0
        if keep > 0 and not wanted[c.id] then
            local have = C_Item.GetItemCount(c.id)
            if have < keep then wanted[c.id] = { need = keep - have, label = ns.CustomSupplyName(c.id) } end
        end
    end
    if not next(wanted) then return {} end
    local budget = math.floor((R().maxSpend or 0) * 10000)
    local spent, lines, hitLimit = 0, {}, false
    for i = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
        local id = GetMerchantItemID and GetMerchantItemID(i)
        local w = id and wanted[id]
        if w then
            local price, stack, available, extended = MerchantInfo(i)
            stack = (stack and stack > 0) and stack or 1
            if price and price > 0 and not extended then
                local unit = price / stack
                local qty = w.need
                if available and available >= 0 then qty = math.min(qty, available * stack) end
                local canAfford = math.floor(math.min(budget - spent, GetMoney()) / unit)
                if canAfford < qty then hitLimit = true end
                qty = math.min(qty, canAfford)
                local maxStack = (GetMerchantItemMaxStack and GetMerchantItemMaxStack(i)) or qty
                maxStack = maxStack > 0 and maxStack or qty
                local left = qty
                while left > 0 do
                    local n = math.min(left, maxStack)
                    BuyMerchantItem(i, n)
                    left = left - n
                end
                if qty > 0 then
                    local cost = math.floor(unit * qty + 0.5)
                    spent = spent + cost
                    lines[#lines + 1] = ("Bought %d %s for %s."):format(qty, C_Item.GetItemNameByID(id) or w.label, Money(cost))
                end
                wanted[id] = nil
            end
        end
    end
    for _, l in ipairs(lines) do ns.Print(l) end
    if hitLimit then
        ns.Print(("Stopped at your limit of %dg per visit (or your gold). Change it on the Supplies tab."):format(R().maxSpend))
    end
    return lines
end

function ns.InitReagents()
    for i = 1, MAX_BUTTONS do
        buttons[i] = ns.CreateReminderButton("ForeverBuffsAndProcsReagentButton" .. i, ns.reagentAnchor, true)
    end
    ns.reagentButtons = buttons
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:RegisterEvent("MERCHANT_SHOW")
    f:RegisterEvent("UNIT_INVENTORY_CHANGED")
    f:RegisterEvent("UPDATE_INVENTORY_DURABILITY")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    f:SetScript("OnEvent", function(_, event)
        if event == "MERCHANT_SHOW" then
            pcall(ns.AutoRepair) -- repair first, then restock with what's left
            -- a moment later, so the vendor's list is filled in
            C_Timer.After(0.3, function() pcall(ns.RestockReagents) end)
        elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
            C_Timer.After(1, function() pcall(OnPlaceChanged) end) -- once the instance info is ready
        elseif event == "GROUP_ROSTER_UPDATE" then
            pcall(OnRosterChanged)
        else
            pcall(ns.UpdateReagents)
        end
    end)
end
