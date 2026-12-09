local ADDON, ns = ...

---------------------------------------------------------------------------
-- Cooldown tracker (1.8.0): your own cooldowns as a cluster of icons, picked per class on the
-- Cooldowns tab (ns.COOLDOWNS), plus racials and spell or item IDs you type in.
-- Modes (cooldowns.mode):
--   "soon"   = shown when ready, and from `soon` seconds (10) before, with the game's timer on it
--   "ready"  = shown only when ready
--   "always" = always shown; greyed with the game's timer while on cooldown
-- A sound (Unsheath by default) when one becomes ready. Shown in combat.
-- Clickable (1.8.0): secure buttons that cast the spell or use the item. In combat secure buttons
-- can't be shown, hidden, moved or given another spell, so when combat starts every tracked
-- cooldown gets a fixed spot (PLAYER_REGEN_DISABLED, still allowed) and in combat icons only fade
-- in and out (alpha); after combat they're packed together again.
-- In combat 12.x may hide cooldown times: then our own casts (UNIT_SPELLCAST_SUCCEEDED) and the
-- cooldown's length seen earlier (or GetSpellBaseCooldown) stand in.
---------------------------------------------------------------------------

ns.MAX_COOLDOWNS = 12
local GCD = 1.5          -- a cooldown this short is the global cooldown: counts as ready
local buttons = {}
local shownCount = 0
local wasReady = {}       -- [id key] = true/false last update (for the sound)
local lengths = {}        -- [id key] = cooldown length last seen readable
local casts = {}          -- [id key] = GetTime() of our last cast of it
ns.cooldownButtons = buttons

local function O() return ns.db.cooldowns end

function ns.IsCooldownEnabled(class, key)
    local t = O().track[class]
    local v = t and t[key]
    if v ~= nil then return v and true or false end
    for _, e in ipairs(ns.COOLDOWNS[class] or {}) do if e.key == key then return e.on and true or false end end
    return false
end

function ns.SetCooldownEnabled(class, key, on)
    O().track[class] = O().track[class] or {}
    O().track[class][key] = on and true or false
    ns.UpdateCooldowns()
end

---------------------------------------------------------------------------
-- What to track: the class's ticked cooldowns, ticked racials, then typed-in IDs
---------------------------------------------------------------------------
local function Plain(s) return type(s) == "string" and s:lower():gsub("[%s%-]", "") or "" end

local function IsPassive(id)
    local fn = (C_Spell and C_Spell.IsSpellPassive) or IsPassiveSpell
    if not fn then return false end
    local ok, v = pcall(fn, id)
    return ok and v == true
end

-- The highest known rank of a spell: by its ID's name, or by a name (Forever's new racials)
local function KnownSpell(id, byName)
    local known = ns.known or ns.ScanSpellbook()
    local name = id and ns.SpellName(id)
    local k = name and known[name]
    if not k and byName then
        local want = Plain(byName)
        for n, v in pairs(known) do
            if Plain(n) == want then k, name = v, n break end
        end
    end
    if not k or IsPassive(k.id) then return nil end
    return k.id, name
end
ns.CooldownKnownSpell = KnownSpell

local function HasItem(id)
    if (C_Item.GetItemCount(id) or 0) > 0 then return true end
    local eq = (C_Item and C_Item.IsEquippedItem) or IsEquippedItem
    return eq and eq(id) and true or false
end

function ns.TrackedCooldowns()
    local out = {}
    local function AddSpell(rank1, tag, byName, key, cd)
        local id, name = KnownSpell(rank1, byName)
        if id then out[#out + 1] = { kind = "spell", id = id, key = key or ("s" .. tostring(rank1)), name = name, tag = tag, cd = cd } end
    end
    for _, class in ipairs({ ns.playerClass, "RACIALS" }) do
        for _, e in ipairs(ns.COOLDOWNS[class] or {}) do
            if ns.IsCooldownEnabled(class, e.key) then AddSpell(e.spell, class, e.name, "c" .. class .. e.key, e.cd) end
        end
    end
    -- Worn on-use trinkets (a use spell); followed when you swap them
    local worn = {}
    if O().trinkets then
        for _, slot in ipairs({ 13, 14 }) do
            local id = GetInventoryItemID("player", slot)
            if id and not worn[id] then
                local spellName = C_Item.GetItemSpell(id)
                if spellName then
                    worn[id] = true
                    out[#out + 1] = { kind = "item", id = id, key = "i" .. id, tag = "trinket",
                        name = C_Item.GetItemNameByID(id) or ("Item " .. id) }
                elseif C_Item.RequestLoadItemDataByID then
                    pcall(C_Item.RequestLoadItemDataByID, id) -- not known yet: ITEM_DATA_LOAD_RESULT updates
                end
            end
        end
    end
    for _, c in ipairs(O().custom) do
        if c.kind == "item" and worn[c.id] then
            -- already tracked as a worn trinket
        elseif c.kind == "item" then
            if HasItem(c.id) then
                out[#out + 1] = { kind = "item", id = c.id, key = "i" .. c.id, name = C_Item.GetItemNameByID(c.id) or ("Item " .. c.id), tag = "custom" }
            end
        else
            AddSpell(c.id, "custom")
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Cooldown of a spell or item: start, duration (0, 0 = ready). nil when unknown.
---------------------------------------------------------------------------
local function ReadSpell(id)
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, id)
        if ok and type(info) == "table" then return ns.CooldownStart(info.startTime), info.duration end
        return nil
    end
    if GetSpellCooldown then
        local start, duration = GetSpellCooldown(id)
        return ns.CooldownStart(start), duration
    end
end

local function ReadItem(id)
    local fn = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
    if not fn then return nil end
    local ok, start, duration = pcall(fn, id)
    if ok then return ns.CooldownStart(start), duration end
end

-- The cooldown's length when the game won't say: seen out of combat, else the game's base
-- cooldown, else Data.lua's cd (from the Forever database)
local function BaseLength(t)
    if lengths[t.key] then return lengths[t.key] end
    local id = t.id
    if t.kind == "item" then
        local _, spellID = C_Item.GetItemSpell(id)
        id = spellID
    end
    if id and GetSpellBaseCooldown then
        local ok, ms = pcall(GetSpellBaseCooldown, id)
        if ok and type(ms) == "number" and not ns.IsSecret(ms) and ms > 0 then return ms / 1000 end
    end
    if t.cd and t.cd > 0 then return t.cd end
end

-- Seconds left (0 = ready), cooldown start, length; secret = worked out from our own casts
function ns.CooldownLeft(t)
    local start, duration
    if t.kind == "item" then start, duration = ReadItem(t.id) else start, duration = ReadSpell(t.id) end
    local now = GetTime()
    if start ~= nil and duration ~= nil and not ns.IsSecret(start) and not ns.IsSecret(duration) then
        if start == 0 or duration <= GCD then return 0, 0, 0 end
        lengths[t.key] = duration
        return math.max(0, start + duration - now), start, duration
    end
    -- Hidden (combat): from our last cast and the length seen before
    local cast, len = casts[t.key], BaseLength(t)
    if cast and len and cast + len > now then return cast + len - now, cast, len, true end
    return 0, 0, 0, true
end

---------------------------------------------------------------------------
-- Icons
---------------------------------------------------------------------------
local function Icon(t)
    if t.kind == "item" then return C_Item.GetItemIconByID(t.id) or 134400 end
    return ns.SpellTexture(t.id) or 134400
end

local function OnEnter(self)
    if not ns.db.tooltips or not self.track or (self:GetAlpha() or 1) <= 0 then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local ok = pcall(function()
        if self.track.kind == "item" then GameTooltip:SetItemByID(self.track.id) else GameTooltip:SetSpellByID(self.track.id) end
    end)
    if not ok then GameTooltip:SetText(self.track.name, 1, 1, 1) end
    local left = ns.CooldownLeft(self.track)
    GameTooltip:AddLine(left > 0 and ("Ready in " .. ns.FormatLeft(left)) or "Ready", left > 0 and 1 or 0.3, left > 0 and 0.82 or 1, left > 0 and 0 or 0.3)
    GameTooltip:Show()
end

local function Button(i)
    local b = buttons[i]
    if b then return b end
    b = ns.CreateReminderButton("ForeverBuffsAndProcsCooldownButton" .. i, ns.cooldownAnchor) -- secure: a click casts
    b.border:Hide()
    b.cd:SetReverse(false) -- the usual Blizzard sweep: dark part = time left
    b.track = false
    b:SetScript("OnEnter", OnEnter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    buttons[i] = b
    ns.SkinIconButton(b)
    return b
end

local timerToken = 0
local function Schedule(delay)
    timerToken = timerToken + 1
    local token = timerToken
    C_Timer.After(math.max(0.05, delay), function()
        if token == timerToken then ns.UpdateCooldowns() end
    end)
end

function ns.PlayCooldownSound()
    local entry
    for _, s in ipairs(ns.SOUNDS or {}) do if s.key == O().soundKey then entry = s end end
    entry = entry or (ns.SOUNDS and ns.SOUNDS[1])
    if entry and ns.PlaySoundEntry then ns.PlaySoundEntry(entry) end
end

function ns.LayoutCooldowns()
    if not ns.cooldownAnchor or InCombatLockdown() then return end
    local size, gap, grow = ns.IconSize("cooldowns"), ns.db.spacing, ns.Grow("cooldowns")
    local count = math.max(shownCount, 1)
    ns.cooldownAnchor:SetSize(ns.ClusterDims(count, size, gap, grow))
    for i, b in ipairs(buttons) do
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint("CENTER", ns.cooldownAnchor, "CENTER", ns.ClusterOffset(i, count, size, gap, grow))
    end
end

-- The click: cast the spell (highest known rank) or use the item (out of combat only)
local function SetAction(b, t)
    if not O().click or not t then
        b:SetAttribute("type", nil)
    elseif t.kind == "item" then
        b:SetAttribute("type", "macro")
        b:SetAttribute("macrotext", "/use item:" .. t.id)
    else
        b:SetAttribute("type", "spell")
        b:SetAttribute("spell", t.id)
    end
end

-- How one icon looks now (allowed in combat: texture, sweep, grey, alpha)
local function Paint(b, s, visible, mode)
    b.icon:SetTexture(Icon(s.t))
    local onCD = s.left > 0
    b.icon:SetDesaturated(onCD and mode == "always")
    if onCD then b.cd:SetCooldown(s.start, s.duration); b.cd:Show() else b.cd:Clear(); b.cd:Hide() end
    b.count:SetText("")
    b:SetAlpha(visible and 1 or 0)
end

local fixed = false -- in combat: every tracked cooldown has its own spot (set at combat start)

function ns.UpdateCooldowns(enteringCombat)
    if not ns.db or not ns.cooldownAnchor then return end
    local o = O()
    local locked = InCombatLockdown() and not enteringCombat
    local list = (o.enabled and not UnitIsDeadOrGhost("player")) and ns.TrackedCooldowns() or {}
    local states, nextIn = {}, nil
    local soon = o.soon or 10
    local function Next(sec) if sec and sec > 0 and (not nextIn or sec < nextIn) then nextIn = sec end end
    for _, t in ipairs(list) do
        local left, start, duration = ns.CooldownLeft(t)
        local ready = left <= 0
        if ready and wasReady[t.key] == false and o.sound then ns.PlayCooldownSound() end
        wasReady[t.key] = ready
        local visible = (o.mode == "always") or ready or (o.mode == "soon" and left <= soon)
        if not ready then
            Next(left)
            if o.mode == "soon" and left > soon then Next(left - soon) end
        end
        states[#states + 1] = { t = t, left = left, start = start, duration = duration, visible = visible }
    end
    if nextIn then Schedule(nextIn + 0.05) end

    if locked then
        -- In combat: nothing moves or changes its click; each icon only fades in or out
        for _, b in ipairs(buttons) do
            if b.track then
                local s
                for _, st in ipairs(states) do if st.t.key == b.track.key then s = st end end
                if s then Paint(b, s, s.visible, o.mode) else b:SetAlpha(0) end
            end
        end
        return
    end

    -- Out of combat (or right as combat starts): choose the icons and place them
    local show = {}
    fixed = enteringCombat and true or false
    for _, s in ipairs(states) do
        if (fixed or s.visible) and #show < ns.MAX_COOLDOWNS then show[#show + 1] = s end
    end
    local preview = #show == 0 and ns.unlocked and o.enabled
    shownCount = preview and 1 or #show
    for i = 1, math.max(#buttons, shownCount) do
        local b = Button(i)
        local s = show[i]
        if s then
            b.track = s.t
            SetAction(b, s.t)
            Paint(b, s, s.visible, o.mode)
            b:Show()
        elseif preview and i == 1 then
            b.track = false
            SetAction(b, nil)
            b.icon:SetTexture(134400)
            b.icon:SetDesaturated(true)
            b.cd:Hide()
            b:SetAlpha(1)
            b:Show()
        else
            b.track = false
            SetAction(b, nil)
            b:Hide()
        end
    end
    ns.cooldownAnchor:SetShown(shownCount > 0)
    ns.LayoutCooldowns()
end

local pending = false
function ns.RequestCooldownUpdate()
    if pending then return end
    pending = true
    C_Timer.After(0.1, function() pending = false; ns.UpdateCooldowns() end)
end

-- Typed-in IDs (Cooldowns > General)
function ns.AddCustomCooldown(kind, id)
    id = tonumber(id)
    if not id or id <= 0 then return false, "Type a number." end
    for _, c in ipairs(O().custom) do if c.kind == kind and c.id == id then return false, "Already tracked." end end
    if kind == "spell" and not ns.SpellName(id) then return false, "No spell with ID " .. id .. "." end
    if kind == "item" and not C_Item.GetItemNameByID(id) and not C_Item.GetItemIconByID(id) then
        if C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
    table.insert(O().custom, { kind = kind, id = id })
    ns.UpdateCooldowns()
    return true
end

function ns.RemoveCustomCooldown(index)
    table.remove(O().custom, index)
    ns.UpdateCooldowns()
end

function ns.DescribeCooldowns()
    local o = O()
    if not o.enabled then return "off" end
    local parts = {}
    for _, t in ipairs(ns.TrackedCooldowns()) do
        local left, _, _, hidden = ns.CooldownLeft(t)
        parts[#parts + 1] = t.name .. " " .. (left > 0 and ns.FormatLeft(left) or "ready") .. (hidden and " (own timing)" or "")
    end
    return "mode " .. o.mode .. "; " .. (#parts > 0 and table.concat(parts, ", ") or "nothing tracked")
end

---------------------------------------------------------------------------
-- Spell and item IDs in tooltips (Cooldowns > General)
---------------------------------------------------------------------------
local function AddIDLine(tip, label, id)
    if not (ns.db and O().tooltipIDs) or not id or ns.IsSecret(id) then return end
    tip:AddDoubleLine(label, tostring(id), 0.6, 0.6, 1, 1, 1, 1)
    tip:Show()
end
ns.AddTooltipIDLine = AddIDLine

local function HookTooltips()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        local T = Enum.TooltipDataType
        local function spell(tip, data) if data and data.id then AddIDLine(tip, "Spell ID", data.id) end end
        if T.Spell then TooltipDataProcessor.AddTooltipPostCall(T.Spell, spell) end
        if T.UnitAura then TooltipDataProcessor.AddTooltipPostCall(T.UnitAura, spell) end
        if T.Item then TooltipDataProcessor.AddTooltipPostCall(T.Item, function(tip, data)
            if data and data.id then AddIDLine(tip, "Item ID", data.id) end
        end) end
        return
    end
    -- Older clients
    if GameTooltip and GameTooltip.HookScript then
        pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetSpell", function(tip)
            local _, id = tip:GetSpell(); AddIDLine(tip, "Spell ID", id)
        end)
        pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetItem", function(tip)
            local _, link = tip:GetItem()
            AddIDLine(tip, "Item ID", link and tonumber(link:match("item:(%d+)")))
        end)
    end
end

---------------------------------------------------------------------------
-- Setup (PLAYER_LOGIN)
---------------------------------------------------------------------------
function ns.InitCooldowns()
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN", "SPELLS_CHANGED", "BAG_UPDATE_DELAYED",
        "PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
        "ITEM_DATA_LOAD_RESULT" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
    pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_DISABLED")
    ev:SetScript("OnEvent", function(_, event, unit, _, spellID)
        if not ns.db then return end
        if event == "PLAYER_REGEN_DISABLED" then
            -- The last moment secure buttons may change: give every tracked cooldown its spot
            ns.UpdateCooldowns(true)
            return
        end
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            if ns.IsSecret(spellID) then return end
            local name = ns.SpellName(spellID)
            for _, t in ipairs(ns.TrackedCooldowns()) do
                local match = (t.kind == "spell" and (t.id == spellID or (name and t.name == name)))
                if t.kind == "item" then local _, sid = C_Item.GetItemSpell(t.id); match = sid == spellID end
                if match then casts[t.key] = GetTime() end
            end
        end
        ns.RequestCooldownUpdate()
    end)
    pcall(HookTooltips)
    ns.UpdateCooldowns()
end
