local ADDON, ns = ...

---------------------------------------------------------------------------
-- Dungeon item counters (1.8.0): e.g. Relic Coffer Keys in Blackrock Depths.
-- A row of small icons, shown only inside that dungeon: "5/12" (or just "5" without a target).
-- Each tooltip lists who looted how many this run. Counts everyone's loot from the game's loot
-- messages. A new run (another copy of the dungeon) starts the count again. Rows: ns.RUN_COUNTERS.
-- Per character: chars[...].runCounters[key] = { lock, uid, started, enterMark, loot = { { who, n, t } } }
---------------------------------------------------------------------------

local function Store(key)
    local chars = ns.root.chars
    chars[ns.charKey] = chars[ns.charKey] or {}
    local c = chars[ns.charKey]
    c.runCounters = c.runCounters or {}
    c.runCounters[key] = c.runCounters[key] or { loot = {} }
    local rec = c.runCounters[key]
    rec.loot = rec.loot or {}
    return rec
end
ns.RunCounterStore = Store

function ns.RunCounterEnabled(c)
    local v = ns.db.runCounters and ns.db.runCounters[c.key]
    if v == nil then return c.on and true or false end
    return v and true or false
end

---------------------------------------------------------------------------
-- Where are we: the counter for the dungeon you're in, if any
---------------------------------------------------------------------------
local function Plain(s) return type(s) == "string" and s:lower():gsub("[%s%-']", "") or "" end

local function Matches(c, name, id)
    if c.instanceID and id == c.instanceID then return true end
    local n = Plain(name)
    if n == "" then return false end
    for _, iname in ipairs(c.instances or {}) do if Plain(iname) == n then return true end end
    return false
end

function ns.AnyRunCounterOn()
    for _, c in ipairs(ns.RUN_COUNTERS or {}) do if ns.RunCounterEnabled(c) then return true end end
    return false
end

-- Every enabled counter of the dungeon you're in (in Data.lua's order)
function ns.CurrentRunCounters()
    local out = {}
    if not (IsInInstance and IsInInstance()) then return out end
    local name, _, _, _, _, _, _, id = GetInstanceInfo()
    if ns.IsSecret(name) or ns.IsSecret(id) then return out end
    for _, c in ipairs(ns.RUN_COUNTERS or {}) do
        if ns.RunCounterEnabled(c) and Matches(c, name, id) then out[#out + 1] = c end
    end
    return out
end
function ns.CurrentRunCounter() return ns.CurrentRunCounters()[1] end

---------------------------------------------------------------------------
-- Which copy of the dungeon: a saved lockout's ID when the game has one, else the instance
-- number inside the IDs of the monsters around you (Creature-0-server-instance-zoneUID-npc-spawn)
---------------------------------------------------------------------------
local function SavedLock(c)
    if not (GetNumSavedInstances and GetSavedInstanceInfo) then return nil end
    for i = 1, GetNumSavedInstances() or 0 do
        local name, id, _, _, locked = GetSavedInstanceInfo(i)
        if locked and id and not ns.IsSecret(id) and Matches(c, name, nil) then return tostring(id) end
    end
end

function ns.RunIDFromGUID(guid)
    if type(guid) ~= "string" or ns.IsSecret(guid) then return nil end
    local parts = {}
    for p in guid:gmatch("[^%-]+") do parts[#parts + 1] = p end
    if (parts[1] == "Creature" or parts[1] == "Vehicle") and parts[5] and parts[5] ~= "0" then return parts[5] end
end

-- A new copy: start again, keeping what was looted since you came in (before we knew)
local function Observe(c, lock, uid, quiet)
    local rec = Store(c.key)
    local new = (lock and rec.lock and rec.lock ~= lock) or (uid and rec.uid and rec.uid ~= uid)
    if new then
        local keep = {}
        for i = (rec.enterMark or #rec.loot) + 1, #rec.loot do keep[#keep + 1] = rec.loot[i] end
        rec.loot = keep
        rec.started = time()
        rec.lock, rec.uid, rec.enterMark = nil, nil, 0
        if not quiet then ns.Print("New " .. (c.dungeon or (c.instances and c.instances[1]) or "dungeon") .. " run: counting its items from 0.") end
    end
    rec.lock = lock or rec.lock
    rec.uid = uid or rec.uid
    rec.started = rec.started or time()
    return new
end
-- All counters of this dungeon see the same copy; one chat line
local function ObserveAll(list, lock, uid)
    local said = false
    for _, c in ipairs(list) do
        if Observe(c, lock, uid, said) then said = true end
    end
end
ns.ObserveRun = Observe

---------------------------------------------------------------------------
-- Loot messages: "You receive loot: [Relic Coffer Key]x2." / "Name receives loot: [Relic Coffer Key]."
---------------------------------------------------------------------------
local function ToPattern(fmt)
    local p = fmt:gsub("%%%d?%$?s", "\001"):gsub("%%%d?%$?d", "\002")
    p = p:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
    p = p:gsub("\001", "(.+)"):gsub("\002", "(%%d+)")
    return "^" .. p .. "$"
end

local patterns
local function LootPatterns()
    if patterns then return patterns end
    local G = function(name, en) local v = _G[name]; return (type(v) == "string" and v ~= "") and v or en end
    patterns = { -- { pattern, self?, order of captures }
        { ToPattern(G("LOOT_ITEM_SELF_MULTIPLE", "You receive loot: %sx%d.")), true },
        { ToPattern(G("LOOT_ITEM_SELF", "You receive loot: %s.")), true },
        { ToPattern(G("LOOT_ITEM_MULTIPLE", "%s receives loot: %sx%d.")), false },
        { ToPattern(G("LOOT_ITEM", "%s receives loot: %s.")), false },
    }
    return patterns
end

-- Returns who, item link, count; or nil
function ns.ParseLootMessage(msg)
    if type(msg) ~= "string" or ns.IsSecret(msg) then return nil end
    for _, p in ipairs(LootPatterns()) do
        local a, b, cnum = msg:match(p[1])
        if a then
            if p[2] then return UnitName("player"), a, tonumber(b) or 1 end
            return a, b, tonumber(cnum) or 1
        end
    end
end

local function IsCountedItem(c, link)
    local id = tonumber(link:match("item:(%d+)"))
    for _, i in ipairs(c.items or {}) do if id == i then return true end end
    local name = link:match("%[(.-)%]") or ""
    for _, n in ipairs(c.itemNames or {}) do if name == n then return true end end
    for _, n in ipairs(c.nameContains or {}) do if name:find(n, 1, true) then return true end end
    return false
end

function ns.CountLoot(msg)
    local list = ns.CurrentRunCounters()
    if #list == 0 then return false end
    local who, link, n = ns.ParseLootMessage(msg)
    if not who then return false end
    who = who:gsub("%-.*$", "") -- no realm
    for _, c in ipairs(list) do
        if IsCountedItem(c, link) then
            local rec = Store(c.key)
            rec.loot[#rec.loot + 1] = { who = who, n = n, t = time() }
            ns.UpdateRunCounter()
            return true
        end
    end
    return false
end

-- Total and per-player counts for this run, most first
function ns.RunCounterTotals(key)
    local rec = Store(key)
    local total, by, order = 0, {}, {}
    for _, e in ipairs(rec.loot) do
        total = total + (e.n or 1)
        if not by[e.who] then by[e.who] = 0; order[#order + 1] = e.who end
        by[e.who] = by[e.who] + (e.n or 1)
    end
    table.sort(order, function(a, b) if by[a] ~= by[b] then return by[a] > by[b] end return a < b end)
    return total, by, order
end

function ns.ResetRunCounter(key)
    local rec = Store(key)
    rec.loot, rec.started, rec.enterMark = {}, time(), 0
    ns.UpdateRunCounter()
end

---------------------------------------------------------------------------
-- The icons: one per counter of this dungeon, in a row at counterPos
---------------------------------------------------------------------------
local MAX_ICONS = 8
local buttons = {}
ns.counterButtons = buttons
local shownCount = 0

local function OnEnter(self)
    local c = self.counter
    if not c or not ns.db.tooltips then return end
    local total, by, order = ns.RunCounterTotals(c.key)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(c.label, 1, 1, 1)
    GameTooltip:AddLine((c.dungeon or (c.instances and c.instances[1]) or "") .. ": this run", 0.8, 0.8, 0.8)
    if c.target then
        GameTooltip:AddLine(total .. " looted of " .. c.target .. (total < c.target and (" (" .. (c.target - total) .. " to go)") or " (enough)"),
            total >= c.target and 0.3 or 1, total >= c.target and 1 or 0.82, total >= c.target and 0.3 or 0)
    else
        GameTooltip:AddLine(total .. " looted", 1, 0.82, 0)
    end
    if #order == 0 then
        GameTooltip:AddLine("None looted yet.", 0.6, 0.6, 0.6)
    else
        for _, who in ipairs(order) do GameTooltip:AddDoubleLine(who, tostring(by[who]), 1, 1, 1, 1, 1, 1) end
    end
    GameTooltip:AddLine("Shift-right-click: count from 0 again", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function Button(i)
    if buttons[i] then return buttons[i] end
    local b = ns.CreateReminderButton("ForeverBuffsAndProcsRunCounter" .. i, ns.counterAnchor, true)
    b.border:Hide()
    b.counter = false
    b:SetScript("OnEnter", OnEnter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self, mouse, down)
        if down or mouse ~= "RightButton" or not IsShiftKeyDown() or not self.counter then return end
        ns.ResetRunCounter(self.counter.key)
        ns.Print(self.counter.label .. ": counting from 0 again.")
    end)
    b:Hide()
    buttons[i] = b
    ns.SkinIconButton(b)
    return b
end

function ns.InitRunCounters()
    for i = 1, MAX_ICONS do Button(i) end
    ns.runCounterButton = buttons[1]

    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "CHAT_MSG_LOOT", "PLAYER_TARGET_CHANGED",
        "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "UPDATE_INSTANCE_INFO" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ev:SetScript("OnEvent", function(_, event, arg1)
        if not ns.db then return end
        if event == "CHAT_MSG_LOOT" then ns.CountLoot(arg1) return end
        local list = ns.CurrentRunCounters()
        if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
            if #list > 0 then
                for _, c in ipairs(list) do local rec = Store(c.key); rec.enterMark = #rec.loot end
                if RequestRaidInfo then pcall(RequestRaidInfo) end -- fills the saved lockouts
                ObserveAll(list, SavedLock(list[1]), nil)
            end
            ns.UpdateRunCounter()
            return
        end
        if #list == 0 then return end
        if event == "UPDATE_INSTANCE_INFO" then
            ObserveAll(list, SavedLock(list[1]), nil)
        else
            local unit = (event == "PLAYER_TARGET_CHANGED" and "target") or (event == "UPDATE_MOUSEOVER_UNIT" and "mouseover") or arg1
            local uid = unit and ns.RunIDFromGUID(UnitGUID(unit))
            if uid then ObserveAll(list, nil, uid) end
        end
        ns.UpdateRunCounter()
    end)
    ns.UpdateRunCounter()
end

function ns.UpdateRunCounter()
    if #buttons == 0 or not ns.db then return end
    local list = ns.CurrentRunCounters()
    local preview = false
    if #list == 0 and ns.unlocked and ns.RUN_COUNTERS and ns.RUN_COUNTERS[1] then list, preview = { ns.RUN_COUNTERS[1] }, true end
    shownCount = math.min(#list, MAX_ICONS)
    for i, b in ipairs(buttons) do
        local c = list[i]
        if c and i <= MAX_ICONS then
            b.counter = (not preview) and c or false
            b.icon:SetTexture(C_Item.GetItemIconByID(c.items[1]) or c.icon or 134400)
            local total = preview and 0 or ns.RunCounterTotals(c.key)
            b.count:SetText(c.target and (total .. "/" .. c.target) or tostring(total))
            if c.target and total >= c.target then b.count:SetTextColor(0.3, 1, 0.3) else b.count:SetTextColor(1, 1, 1) end
            if b.icon.SetDesaturated then b.icon:SetDesaturated(preview) end
            b:Show()
        else
            b.counter = false
            b:Hide()
        end
    end
    ns.counterAnchor:SetShown(shownCount > 0)
    ns.LayoutRunCounter(true)
end

function ns.LayoutRunCounter(noUpdate)
    if not ns.counterAnchor then return end
    local size, gap, grow = ns.IconSize("counters"), ns.db.spacing, ns.Grow("counters")
    local count = math.max(shownCount, 1)
    ns.counterAnchor:SetSize(ns.ClusterDims(count, size, gap, grow))
    for i, b in ipairs(buttons) do
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint("CENTER", ns.counterAnchor, "CENTER", ns.ClusterOffset(i, count, size, gap, grow))
    end
    if not noUpdate then ns.UpdateRunCounter() end
end

function ns.DescribeRunCounter()
    local list = ns.CurrentRunCounters()
    if #list == 0 then return "not in a counted dungeon" end
    local parts = {}
    for _, c in ipairs(list) do
        local total, by, order = ns.RunCounterTotals(c.key)
        local who = {}
        for _, n in ipairs(order) do who[#who + 1] = n .. " " .. by[n] end
        parts[#parts + 1] = c.label .. " " .. total .. (c.target and ("/" .. c.target) or "")
            .. (#who > 0 and (" (" .. table.concat(who, ", ") .. ")") or "")
    end
    local rec = Store(list[1].key)
    return table.concat(parts, "; ") .. "; this copy: lock " .. tostring(rec.lock or "-") .. ", instance " .. tostring(rec.uid or "-")
end
