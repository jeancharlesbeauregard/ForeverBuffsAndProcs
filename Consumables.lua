local ADDON, ns = ...

--[[
  Consumable picker, shared by reminders that use an item from your bags (food now; elixirs and
  potions later). Left-click the reminder uses the chosen item. Right-click opens a pop-out of
  every matching item in your bags: clicking one makes it the choice (it doesn't use it).
  The choice is saved per character (bags differ). If the chosen item is gone, the first
  matching item in the bags is used instead.
  Out of combat only: the buff row is hidden in combat, and the pop-out closes when combat starts.

  ns.CONSUMABLE_KINDS[kind] = {
      label = "buff food",
      Match = function(itemID, bag, slot) -> true when this item belongs to the kind
  }
]]

---------------------------------------------------------------------------
-- Kinds
---------------------------------------------------------------------------
local FOOD_CLASS, FOOD_SUBCLASS = 0, 5 -- Consumable > Food & Drink

-- Tooltip lines of a bag item (English text: "Well Fed"), cached per item
local tipCache = {}
local function TooltipHas(itemID, bag, slot, words)
    local key = itemID .. ":" .. words[1]
    if tipCache[key] ~= nil then return tipCache[key] end
    if not (C_TooltipInfo and C_TooltipInfo.GetBagItem) then return false end
    local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
    if not ok or not data or not data.lines or #data.lines == 0 then return false end -- not loaded yet: ask again later
    local found, complete = false, false
    for _, line in ipairs(data.lines) do
        local text = (line.leftText or ""):lower()
        for _, w in ipairs(words) do
            if text:find(w, 1, true) then found = true end
        end
        -- Food always has a "Use:" line. Right after login the game may not have loaded the item
        -- yet and gives only its name (1.1.3 fix: that used to be remembered as "not buff food"
        -- until a reload).
        if text:find("^use:") then complete = true end
    end
    if found or complete then
        tipCache[key] = found -- only remember a complete answer
    elseif C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemID) -- check again when it arrives (events below)
    end
    return found
end

-- Item details arriving after login: look at the bags again
local loader = CreateFrame("Frame")
for _, e in ipairs({ "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }) do pcall(loader.RegisterEvent, loader, e) end
loader:SetScript("OnEvent", function() if ns.db and ns.RequestBuffUpdate then ns.RequestBuffUpdate() end end)

ns.CONSUMABLE_KINDS = {
    food = {
        label = "buff food",
        Match = function(itemID, bag, slot)
            local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
            if classID ~= FOOD_CLASS or subClassID ~= FOOD_SUBCLASS then return false end
            return TooltipHas(itemID, bag, slot, ns.WELL_FED_WORDS)
        end,
    },
}

-- Flasks, elixirs and buff potions: one kind per slot in ns.CONSUMABLE_SLOTS
for _, slot in ipairs(ns.CONSUMABLE_SLOTS) do
    local set = {}
    for _, id in ipairs(slot.items) do set[id] = true end
    slot.itemSet = set
    ns.CONSUMABLE_KINDS["slot_" .. slot.key] = {
        label = slot.noun,
        Match = function(itemID) return set[itemID] == true end,
    }
end

-- The buff an item gives (its use spell's name), cached; nil while the item isn't loaded yet
local buffNames = {}
---------------------------------------------------------------------------
-- Consumables added by item ID (1.8.4): { id, weapon } in ns.db.consumables.custom, in the order added.
-- weapon = true: an oil or stone (covered by a weapon enchant), else a buff item (covered by its buff).
---------------------------------------------------------------------------
ns.MAX_CUSTOM_CONSUMABLES = 4

function ns.CustomConsumables()
    local c = ns.db.consumables
    c.custom = c.custom or {}
    return c.custom
end

-- A guess: Consumable > Item Enhancement (class 0, subclass 6) goes on a weapon; else a buff item
function ns.GuessWeaponItem(id)
    local ok, _, _, _, _, _, classID, subClassID = pcall(C_Item.GetItemInfoInstant, id)
    return ok and classID == 0 and subClassID == 6 or false
end

-- Returns true, or false and the reason (shown in red under the ID box)
function ns.AddCustomConsumable(id)
    id = tonumber(id)
    if not id or id <= 0 or id % 1 ~= 0 then return false, "Type an item ID (a number)." end
    local list = ns.CustomConsumables()
    for _, c in ipairs(list) do if c.id == id then return false, "Already added." end end
    for _, slot in ipairs(ns.CONSUMABLE_SLOTS) do
        for _, item in ipairs(slot.items) do
            if item == id then return false, "Already in " .. slot.label .. ": tick it above." end
        end
    end
    if #list >= ns.MAX_CUSTOM_CONSUMABLES then return false, "The list is full (" .. ns.MAX_CUSTOM_CONSUMABLES .. ")." end
    if C_Item.GetItemInfoInstant then
        local ok, known = pcall(C_Item.GetItemInfoInstant, id)
        if ok and not known then return false, "No item with ID " .. id .. "." end
    end
    if not C_Item.GetItemNameByID(id) and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, id) -- the name arrives a moment later
    end
    list[#list + 1] = { id = id, weapon = ns.GuessWeaponItem(id) or nil }
    ns.RequestBuffUpdate()
    return true
end

function ns.RemoveCustomConsumable(index)
    table.remove(ns.CustomConsumables(), index)
    ns.RequestBuffUpdate()
end

function ns.ItemBuffName(itemID)
    if buffNames[itemID] then return buffNames[itemID] end
    local get = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    local name = get and get(itemID)
    if type(name) == "string" and name ~= "" then
        buffNames[itemID] = name
        return name
    end
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
end

---------------------------------------------------------------------------
-- Bags and choices
---------------------------------------------------------------------------
-- Every matching item in the bags: { { itemID, count, icon, name }, ... } sorted by name
function ns.ConsumableItems(kind)
    local def = ns.CONSUMABLE_KINDS[kind]
    local list, seen = {}, {}
    if not def then return list end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and not seen[id] then
                local ok, match = pcall(def.Match, id, bag, slot)
                if ok and match then
                    seen[id] = true
                    list[#list + 1] = {
                        itemID = id, count = C_Item.GetItemCount(id),
                        icon = C_Item.GetItemIconByID(id) or 134400,
                        name = C_Item.GetItemNameByID(id) or ("item " .. id),
                    }
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

local function Choices()
    local chars = ns.root.chars
    chars[ns.charKey] = chars[ns.charKey] or {}
    local c = chars[ns.charKey]
    c.consumables = c.consumables or {}
    return c.consumables
end

function ns.SetConsumableChoice(kind, itemID)
    Choices()[kind] = itemID
    ns.RequestBuffUpdate()
end

-- The item a reminder should use: your choice if it's in the bags, else the first match. Plus the list.
function ns.ConsumableChoice(kind)
    local list = ns.ConsumableItems(kind)
    local wanted = Choices()[kind]
    for _, it in ipairs(list) do
        if it.itemID == wanted then return it, list end
    end
    return list[1], list
end

-- Fills a reminder's need so it uses the chosen item and opens the picker on right-click
function ns.ConsumableNeed(kind, need)
    local it, list = ns.ConsumableChoice(kind)
    need.picker = kind
    if not it then
        need.info = true
        need.missingItem = true
        need.tip = (need.tip and (need.tip .. "\n") or "") .. "No " .. ns.CONSUMABLE_KINDS[kind].label .. " in your bags."
        return need
    end
    need.info = nil
    need.itemID = it.itemID
    need.macro = "/use item:" .. it.itemID
    need.texture = it.icon
    need.count = it.count
    need.tip = (need.tip and (need.tip .. "\n") or "") .. "Click to use it. Right-click to choose another (" .. #list .. " in your bags)."
    return need
end

---------------------------------------------------------------------------
-- Pop-out
---------------------------------------------------------------------------
local flyout, flyButtons = nil, {}
local PER_COLUMN = 8

local function FlyButton(i)
    local b = flyButtons[i]
    if b then return b end
    b = CreateFrame("Button", nil, flyout)
    b:RegisterForClicks("AnyUp")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b.chosen = b:CreateTexture(nil, "OVERLAY")
    b.chosen:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    b.chosen:SetBlendMode("ADD")
    b.chosen:SetAllPoints()
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:AddLine("Click to pick it. Then left-click the reminder to use it.", 0.3, 1, 0.3)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:SetScript("OnClick", function(self)
        ns.SetConsumableChoice(flyout.kind, self.itemID)
        ns.CloseConsumablePicker()
    end)
    flyButtons[i] = b
    return b
end

function ns.CloseConsumablePicker()
    if flyout then flyout:Hide() end
end

function ns.OpenConsumablePicker(owner, kind)
    if InCombatLockdown() then return end
    if not flyout then
        flyout = CreateFrame("Frame", "ForeverBuffsAndProcsConsumablePicker", UIParent)
        flyout:SetFrameStrata("DIALOG")
        flyout:EnableMouse(true)
        flyout.bg = flyout:CreateTexture(nil, "BACKGROUND")
        flyout.bg:SetAllPoints()
        flyout.bg:SetColorTexture(0, 0, 0, 0.6)
        flyout.title = flyout:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        flyout.title:SetPoint("BOTTOM", flyout, "TOP", 0, 2)
        tinsert(UISpecialFrames, "ForeverBuffsAndProcsConsumablePicker") -- Escape closes it
        ns.SkinMenu(flyout)
        local ev = CreateFrame("Frame")
        ev:RegisterEvent("PLAYER_REGEN_DISABLED")
        ev:SetScript("OnEvent", ns.CloseConsumablePicker)
    end
    if flyout:IsShown() and flyout.owner == owner then flyout:Hide() return end
    local it, list = ns.ConsumableChoice(kind)
    flyout.kind, flyout.owner = kind, owner
    local size, gap = math.floor(ns.db.buffSize * 0.9), 2
    for _, b in ipairs(flyButtons) do b:Hide() end
    for i, entry in ipairs(list) do
        local b = FlyButton(i)
        local col, row = math.floor((i - 1) / PER_COLUMN), (i - 1) % PER_COLUMN
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT", flyout, "BOTTOMLEFT", gap + col * (size + gap), gap + row * (size + gap))
        b.itemID = entry.itemID
        b.icon:SetTexture(entry.icon)
        b.count:SetText(entry.count > 1 and entry.count or "")
        b.chosen:SetShown(it and entry.itemID == it.itemID or false)
        b:Show()
    end
    local n = math.max(#list, 1)
    local cols, rows = math.ceil(n / PER_COLUMN), math.min(n, PER_COLUMN)
    flyout:SetSize(gap + cols * (size + gap), gap + rows * (size + gap))
    flyout:ClearAllPoints()
    flyout:SetPoint("BOTTOM", owner, "TOP", 0, 6)
    flyout.title:SetText(#list > 0 and ("Choose your " .. ns.CONSUMABLE_KINDS[kind].label)
        or ("No " .. ns.CONSUMABLE_KINDS[kind].label .. " in your bags"))
    flyout:Show()
end

function ns.ConsumablePickerShown()
    return flyout and flyout:IsShown() and flyout.kind or nil
end
