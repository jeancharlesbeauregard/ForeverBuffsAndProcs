local ADDON, ns = ...

---------------------------------------------------------------------------
-- XP and reputation bars (1.7.0): an XP bar and up to 5 reputation bars, stacked
-- under the minimap like ElvUI's data bars (or anywhere, once moved in Movers).
-- Plain frames (not secure), so they update and may show or hide in combat.
-- Tracked reputations are per character (chars[...].reps); settings are per profile (db.bars).
---------------------------------------------------------------------------

ns.MAX_REPS = 5
local GAP = 1 -- between two bars (their 1-pixel black edges touch, like ElvUI)

-- Frames found under the minimap that the bars go below when attached (ElvUI's info panel
-- and its own data bars). Only those that are shown and sit right under the minimap count.
ns.BARS_STACK_BELOW = {
    "MinimapPanel",
    "ElvUI_ExperienceBarHolder", "ElvUI_ExperienceBar",
    "ElvUI_ReputationBarHolder", "ElvUI_ReputationBar",
    "ElvUI_HonorBarHolder", "ElvUI_HonorBar",
    "ElvUI_ThreatBarHolder", "ElvUI_ThreatBar",
}

local STANDING_EN = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
local STANDING_COLORS = { -- the game's FACTION_BAR_COLORS, used when the client has none
    { r = 0.8, g = 0.3, b = 0.22 }, { r = 0.8, g = 0.3, b = 0.22 }, { r = 0.75, g = 0.27, b = 0 },
    { r = 0.9, g = 0.7, b = 0 }, { r = 0, g = 0.6, b = 0.1 }, { r = 0, g = 0.6, b = 0.1 },
    { r = 0, g = 0.6, b = 0.1 }, { r = 0, g = 0.6, b = 0.1 },
}
local XP_COLOR = { 0, 0.4, 1 }          -- like ElvUI's XP bar
local RESTED_COLOR = { 1, 0.3, 1, 0.6 }  -- rested part, behind the XP (strong enough to see on the Blizzard texture)

function ns.StandingLabel(n)
    local g = _G["FACTION_STANDING_LABEL" .. tostring(n)]
    if type(g) == "string" and g ~= "" then return g end
    return STANDING_EN[n] or "?"
end

-- "|cffrrggbb" for a { r, g, b } colour
function ns.ColorCode(c)
    local function h(v) return math.max(0, math.min(255, math.floor((v or 0) * 255 + 0.5))) end
    return string.format("|cff%02x%02x%02x", h(c.r), h(c.g), h(c.b))
end

function ns.StandingColor(n)
    local c = type(FACTION_BAR_COLORS) == "table" and FACTION_BAR_COLORS[n] or nil
    if type(c) == "table" and c.r then return c end
    return STANDING_COLORS[n] or STANDING_COLORS[4]
end

local function Secret(...)
    for i = 1, select("#", ...) do if ns.IsSecret(select(i, ...)) then return true end end
    return false
end

---------------------------------------------------------------------------
-- Faction data: the 12.x C_Reputation tables, or the old globals
-- Each faction becomes { id, name, reaction, min, max, value, isHeader, hasRep, collapsed }
---------------------------------------------------------------------------
local function FromTable(d)
    if type(d) ~= "table" or not d.name or d.name == "" then return nil end
    return {
        id = d.factionID, name = d.name, reaction = d.reaction or 4,
        min = d.currentReactionThreshold or 0, max = d.nextReactionThreshold or 0, value = d.currentStanding or 0,
        isHeader = d.isHeader and true or false,
        hasRep = (not d.isHeader) or (d.isHeaderWithRep and true or false),
        collapsed = d.isCollapsed and true or false,
    }
end

local function FromGlobals(name, _, standing, bmin, bmax, value, _, _, isHeader, collapsed, hasRep, _, _, id)
    if not name or name == "" then return nil end
    return {
        id = id, name = name, reaction = standing or 4, min = bmin or 0, max = bmax or 0, value = value or 0,
        isHeader = isHeader and true or false, hasRep = (not isHeader) or (hasRep and true or false),
        collapsed = collapsed and true or false,
    }
end

function ns.FactionByID(id)
    if not id then return nil end
    local f
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local ok, d = pcall(C_Reputation.GetFactionDataByID, id)
        if ok then f = FromTable(d) end
    elseif GetFactionInfoByID then
        f = FromGlobals(GetFactionInfoByID(id))
    end
    if f then f.id = f.id or id end
    if f and Secret(f.value, f.min, f.max, f.reaction) then return nil end
    return f
end

local function NumFactions()
    if C_Reputation and C_Reputation.GetNumFactions then return C_Reputation.GetNumFactions() or 0 end
    return GetNumFactions and GetNumFactions() or 0
end

local function FactionAt(i)
    if C_Reputation and C_Reputation.GetFactionDataByIndex then
        local ok, d = pcall(C_Reputation.GetFactionDataByIndex, i)
        return ok and FromTable(d) or nil
    end
    return GetFactionInfo and FromGlobals(GetFactionInfo(i)) or nil
end

local function ExpandAt(i)
    if C_Reputation and C_Reputation.ExpandFactionHeader then pcall(C_Reputation.ExpandFactionHeader, i)
    elseif ExpandFactionHeader then pcall(ExpandFactionHeader, i) end
end
local function CollapseAt(i)
    if C_Reputation and C_Reputation.CollapseFactionHeader then pcall(C_Reputation.CollapseFactionHeader, i)
    elseif CollapseFactionHeader then pcall(CollapseFactionHeader, i) end
end

-- Every faction the character knows, headers included, in the game's order. Collapsed headers
-- are opened to see inside, then closed again, so the game's Reputation pane looks the same.
local scanning = false
function ns.AllFactions()
    if scanning then return {} end
    scanning = true
    local opened, list = {}, {}
    local ok, err = pcall(function()
        local i = 1
        while i <= NumFactions() and i <= 500 do
            local f = FactionAt(i)
            if f and f.isHeader and f.collapsed then
                ExpandAt(i)
                opened[f.name] = true
                f.collapsed = false
            end
            if f then list[#list + 1] = f end
            i = i + 1
        end
        for j = NumFactions(), 1, -1 do -- close what we opened, last first (indexes above stay put)
            local f = FactionAt(j)
            if f and f.isHeader and opened[f.name] and not f.collapsed then CollapseAt(j) end
        end
    end)
    scanning = false
    if not ok and geterrorhandler then geterrorhandler()(err) end
    return list
end

---------------------------------------------------------------------------
-- Tracked reputations (per character)
---------------------------------------------------------------------------
local function CharStore()
    local chars = ns.root.chars
    chars[ns.charKey] = chars[ns.charKey] or {}
    local c = chars[ns.charKey]
    c.reps = c.reps or {}                   -- faction IDs, top to bottom
    c.repsDismissed = c.repsDismissed or {} -- [id] = true: unticked by hand, never added again automatically
    return c
end

function ns.TrackedReps() return CharStore().reps end

function ns.IsRepTracked(id)
    for _, v in ipairs(ns.TrackedReps()) do if v == id then return true end end
    return false
end

-- Tick (on) or untick (off) a reputation. Returns false when all 5 slots are taken.
function ns.SetRepTracked(id, on, auto)
    local c = CharStore()
    if on then
        if ns.IsRepTracked(id) then return true end
        if #c.reps >= ns.MAX_REPS then return false end
        c.reps[#c.reps + 1] = id
        if not auto then c.repsDismissed[id] = nil end
    else
        for i = #c.reps, 1, -1 do if c.reps[i] == id then table.remove(c.reps, i) end end
        if not auto then c.repsDismissed[id] = true end
    end
    ns.UpdateBars()
    if ns.RefreshOptions then ns.RefreshOptions() end
    return true
end

-- Move a tracked reputation up (-1) or down (+1)
function ns.MoveRep(id, delta)
    local reps = ns.TrackedReps()
    for i, v in ipairs(reps) do
        if v == id then
            local j = i + delta
            if j >= 1 and j <= #reps then reps[i], reps[j] = reps[j], reps[i] end
            break
        end
    end
    ns.UpdateBars()
    if ns.RefreshOptions then ns.RefreshOptions() end
end

---------------------------------------------------------------------------
-- Automatic tracking: a reputation that goes up fills a free slot
---------------------------------------------------------------------------
local snapshot      -- [id] = value last seen (nil until the first full scan)
local chatGain = false -- the game said some reputation changed

local function Remember(f) if f.id and f.hasRep then snapshot[f.id] = f.value end end

-- New factions (first time you gain with them) count as gains too
local function AutoAdd(f)
    local c = CharStore()
    if not (ns.db.bars.enabled and ns.db.bars.auto) then return false end
    if ns.IsRepTracked(f.id) or c.repsDismissed[f.id] or #c.reps >= ns.MAX_REPS then return false end
    ns.SetRepTracked(f.id, true, true)
    ns.Print("Now tracking " .. f.name .. " (" .. #c.reps .. "/" .. ns.MAX_REPS .. "). Change it in /fbp > Reputation.")
    return true
end

function ns.FullRepScan()
    local list = ns.AllFactions()
    ns.factionList = list
    local first = snapshot == nil
    snapshot = snapshot or {}
    for _, f in ipairs(list) do
        if f.id and f.hasRep then
            if not first and snapshot[f.id] == nil then AutoAdd(f) end
            Remember(f)
        end
    end
    return list
end

local function CheckGains()
    if not snapshot then return false end
    local gained = false
    for id, old in pairs(snapshot) do
        local f = ns.FactionByID(id)
        if f then
            if f.value > old then gained = true; AutoAdd(f) end
            snapshot[id] = f.value
        end
    end
    for i = 1, NumFactions() do -- factions shown in the game's list that we haven't seen yet
        local f = FactionAt(i)
        if f and f.id and f.hasRep and snapshot[f.id] == nil then
            gained = true
            AutoAdd(f)
            Remember(f)
        end
    end
    return gained
end

---------------------------------------------------------------------------
-- Bars
---------------------------------------------------------------------------
local bars = {} -- [1] = XP, [2..6] = reputations
ns.statusBars = bars

local function BarTexture() return ns.IsMinimal() and (ns.Media()) or "Interface\\TargetingFrame\\UI-StatusBar" end

local function FontSize()
    local h = ns.db.bars.height or 14
    return math.max(8, math.min(20, math.floor(h * 0.72 + 0.5)))
end

local function OnEnter(self)
    if not ns.db.tooltips or not self.tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    for i, line in ipairs(self.tip) do
        if i == 1 then GameTooltip:SetText(line, 1, 1, 1) else GameTooltip:AddLine(line, 0.9, 0.9, 0.9) end
    end
    GameTooltip:Show()
end

local function OnClick(self, button)
    if button == "RightButton" then
        if InCombatLockdown() then return end
        if ns.ShowOptionsPage then ns.ShowOptionsPage("reputation") end
    elseif self.factionID and ToggleCharacter then
        pcall(ToggleCharacter, "ReputationFrame")
    end
end

local function CreateBar(i)
    local b = CreateFrame("StatusBar", "ForeverBuffsAndProcsStatusBar" .. i, ns.barsAnchor)
    b.edge = b:CreateTexture(nil, "BACKGROUND", nil, -8) -- 1-pixel black edge
    b.edge:SetPoint("TOPLEFT", -1, 1)
    b.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    b.edge:SetColorTexture(0, 0, 0, 1)
    b.bg = b:CreateTexture(nil, "BACKGROUND", nil, -7)
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0.1, 0.1, 0.1, 0.8)
    b.isXP, b.rested, b.tip, b.factionID, b.filled = i == 1, false, false, false, false
    if i == 1 then -- rested XP: a texture above the background and below the XP fill (ARTWORK)
        b.rested = b:CreateTexture(nil, "BORDER")
        b.rested:SetPoint("TOPLEFT")
        b.rested:SetPoint("BOTTOMLEFT")
        b.restedFrac = 0
        b:SetScript("OnSizeChanged", function(self) self.rested:SetWidth(math.max(1, (self:GetWidth() or 0) * self.restedFrac)) end)
    end
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", 2, 0)
    b.text:SetPoint("RIGHT", -2, 0)
    b.text:SetJustifyH("CENTER")
    if b.text.SetWordWrap then b.text:SetWordWrap(false) end
    b:EnableMouse(true)
    b:SetScript("OnEnter", OnEnter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnMouseUp", OnClick)
    b:Hide()
    bars[i] = b
    return b
end

local function StyleBar(b)
    local tex = BarTexture()
    b:SetStatusBarTexture(tex)
    if b.rested then b.rested:SetTexture(tex) end
    local size = FontSize()
    if ns.IsMinimal() then
        local _, font = ns.Media()
        b.text:SetFont(font, size, "OUTLINE")
    else
        b.text:SetFontObject("GameFontHighlightSmall")
        local file, _, flags = b.text:GetFont()
        if file then b.text:SetFont(file, size, flags) end
    end
end

local function Comma(n)
    local s = tostring(math.floor((n or 0) + 0.5))
    local k
    repeat s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until k == 0
    return s
end

local function Percent(v)
    if v == math.floor(v) then return string.format("%d%%", v) end
    local t = string.format("%.1f", v)
    if t == "100.0" then t = "99.9" end -- not full yet
    return t .. "%"
end

---------------------------------------------------------------------------
-- What each bar shows
---------------------------------------------------------------------------
local function MaxLevel()
    if GetMaxLevelForPlayerExpansion then local ok, v = pcall(GetMaxLevelForPlayerExpansion); if ok and v then return v end end
    if GetMaxPlayerLevel then local ok, v = pcall(GetMaxPlayerLevel); if ok and v then return v end end
    return MAX_PLAYER_LEVEL or 60
end

function ns.XPBarWanted()
    local o = ns.db.bars
    if not o.xp then return false end
    if IsXPUserDisabled and IsXPUserDisabled() then return false end
    if o.xpHideMax and (UnitLevel("player") or 1) >= MaxLevel() then return false end
    return true
end

local function FillXP(b)
    local cur, max, rested = UnitXP("player"), UnitXPMax("player"), GetXPExhaustion and GetXPExhaustion() or 0
    if Secret(cur, max, rested) then return b.filled end -- keep what it showed
    max = (max and max > 0) and max or 1
    cur = cur or 0
    rested = rested or 0
    local level = UnitLevel("player") or 1
    local pct = cur / max * 100
    b:SetMinMaxValues(0, max)
    b:SetValue(cur)
    b:SetStatusBarColor(XP_COLOR[1], XP_COLOR[2], XP_COLOR[3], 1)
    b.restedFrac = math.min(1, (cur + rested) / max)
    b.rested:SetWidth(math.max(1, (b:GetWidth() or 0) * b.restedFrac))
    b.rested:SetVertexColor(RESTED_COLOR[1], RESTED_COLOR[2], RESTED_COLOR[3], RESTED_COLOR[4])
    local showRested = ns.db.bars.rested and rested > 0
    b.rested:SetShown(showRested)
    local text = "Level " .. level .. " : " .. Percent(pct)
    if showRested then text = text .. "  |cffff80ffR: " .. Percent(rested / max * 100) .. "|r" end
    b.text:SetText(text)
    b.factionID = false
    b.tip = { "Experience", "Level " .. level,
        "XP: " .. Comma(cur) .. " / " .. Comma(max) .. " (" .. Percent(pct) .. ")",
        "Remaining: " .. Comma(max - cur) }
    if rested > 0 then b.tip[#b.tip + 1] = "Rested: " .. Comma(rested) .. " (" .. Percent(rested / max * 100) .. ")" end
    b.tip[#b.tip + 1] = "|cff999999Right-click: Reputation tab options|r"
    b.filled = true
    return true
end

-- Progress inside the current standing: value, span, percent, maxed (Exalted at the cap)
function ns.RepProgress(f)
    local span = (f.max or 0) - (f.min or 0)
    if span <= 0 then return 1, 1, 100, true end
    local v = math.max(0, math.min(span, f.value - f.min))
    return v, span, v / span * 100, false
end

local function FillRep(b, id)
    local f = ns.FactionByID(id)
    if not f then return b.filled and b.factionID == id end
    local v, span, pct, maxed = ns.RepProgress(f)
    local c = ns.StandingColor(f.reaction)
    local standing = ns.StandingLabel(f.reaction)
    b:SetMinMaxValues(0, span)
    b:SetValue(v)
    b:SetStatusBarColor(c.r, c.g, c.b, 1)
    if maxed then
        b.text:SetText(f.name .. ": [" .. standing .. "]")
    else
        b.text:SetText(f.name .. ": " .. Percent(pct) .. " [" .. standing .. "]")
    end
    b.factionID = id
    local hex = ns.ColorCode(c)
    b.tip = { f.name, hex .. standing .. "|r" }
    if not maxed then
        b.tip[#b.tip + 1] = Comma(v) .. " / " .. Comma(span) .. " (" .. Percent(pct) .. ")"
        b.tip[#b.tip + 1] = "Remaining: " .. Comma(span - v)
    end
    b.tip[#b.tip + 1] = "|cff999999Click: Reputation pane. Right-click: Reputation tab options|r"
    b.filled = true
    return true
end

---------------------------------------------------------------------------
-- Layout: stacked from the top; attached under the minimap or at barsPos
---------------------------------------------------------------------------
local function ScreenBox(f)
    if type(f) ~= "table" or not f.GetLeft then return nil end
    local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
    if type(l) ~= "number" or type(r) ~= "number" or type(t) ~= "number" or type(b) ~= "number" then return nil end
    if Secret(l, r, t, b) then return nil end
    local s = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    return l * s, r * s, t * s, b * s
end

-- How far below the minimap's bottom edge the bars start: past ElvUI's info panel and data
-- bars when they sit right under it
function ns.BarsDrop()
    local ml, mr, _, mb = ScreenBox(Minimap)
    if not ml then return 0 end
    local bottom, found = mb, true
    local guard = 0
    while found and guard < 20 do
        found, guard = false, guard + 1
        for _, name in ipairs(ns.BARS_STACK_BELOW) do
            local f = _G[name]
            if type(f) == "table" and f.IsVisible and f:IsVisible() then
                local l, r, t, b = ScreenBox(f)
                local cx = l and (l + r) / 2
                if l and b < bottom and t <= bottom + 4 and t >= bottom - 12 and cx >= ml and cx <= mr then
                    bottom, found = b, true
                end
            end
        end
    end
    return mb - bottom
end

local function Attached()
    return ns.db.bars.attach and type(Minimap) == "table" and Minimap.IsShown and Minimap:IsShown() and true or false
end
ns.BarsAttached = Attached

local shownList = {}
local function PlaceBars()
    local a = ns.barsAnchor
    local o = ns.db.bars
    local h = o.height or 14
    local n = #shownList
    local total = n > 0 and (n * h + (n - 1) * GAP) or h
    a:ClearAllPoints()
    if Attached() then
        local y = -(ns.BarsDrop() + 2)
        a:SetPoint("TOPLEFT", Minimap, "BOTTOMLEFT", 0, y)
        a:SetPoint("TOPRIGHT", Minimap, "BOTTOMRIGHT", 0, y)
        a:SetHeight(total)
        -- Keep barsPos on the bars, so moving them in Movers starts from where they are
        local cx, cy = a:GetCenter()
        local ux, uy = UIParent:GetCenter()
        if type(cx) == "number" and type(ux) == "number" and not Secret(cx, cy) then
            ns.db.barsPos.x = math.floor(cx - ux + 0.5)
            ns.db.barsPos.y = math.floor(cy - uy + 0.5)
        end
    else
        a:SetSize(o.width or 200, total)
        ns.ApplyAnchor(a, ns.db.barsPos)
    end
    for i, b in ipairs(shownList) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", a, "TOPLEFT", 0, -(i - 1) * (h + GAP))
        b:SetPoint("TOPRIGHT", a, "TOPRIGHT", 0, -(i - 1) * (h + GAP))
        b:SetHeight(h)
    end
end

function ns.LayoutBars()
    if not ns.barsAnchor or not ns.db then return end
    for _, b in ipairs(bars) do StyleBar(b) end
    ns.UpdateBars() -- refill: a new bar texture may drop the colour; also places them
    if ns.UpdateMovers and ns.unlocked then ns.UpdateMovers() end
end

-- Fill and show the bars that are wanted, in order: XP, then the tracked reputations
function ns.UpdateBars()
    if not ns.barsAnchor or not ns.db or #bars == 0 then return end
    local o = ns.db.bars
    wipe(shownList)
    local active = o.enabled and not (o.hideCombat and InCombatLockdown())
    if active and ns.XPBarWanted() and FillXP(bars[1]) then shownList[#shownList + 1] = bars[1] end
    if active then
        local slot = 2
        for _, id in ipairs(ns.TrackedReps()) do
            local b = bars[slot]
            if b and FillRep(b, id) then shownList[#shownList + 1] = b; slot = slot + 1 end
        end
    end
    -- While moving frames: something to grab even with nothing to show
    if #shownList == 0 and ns.unlocked and o.enabled then
        local b = bars[2]
        b:SetMinMaxValues(0, 1); b:SetValue(1)
        b:SetStatusBarColor(0.4, 0.4, 0.4, 1)
        b.text:SetText("XP and reputation bars")
        b.tip, b.factionID, b.filled = false, false, false
        shownList[1] = b
    end
    local shown = {}
    for _, b in ipairs(shownList) do shown[b] = true end
    for _, b in ipairs(bars) do b:SetShown(shown[b] or false) end
    ns.barsAnchor:SetShown(#shownList > 0)
    PlaceBars()
end

local pendingUpdate = false
function ns.RequestBarsUpdate()
    if pendingUpdate then return end
    pendingUpdate = true
    C_Timer.After(0.2, function()
        pendingUpdate = false
        if not ns.db then return end
        local gained = CheckGains()
        if chatGain and not gained and snapshot and not InCombatLockdown() then
            ns.FullRepScan() -- a faction under a closed header, or one seen for the first time
        end
        chatGain = false
        ns.UpdateBars()
    end)
end

---------------------------------------------------------------------------
-- Debug (/fbp debug)
---------------------------------------------------------------------------
function ns.DescribeBars()
    local o = ns.db.bars
    if not o.enabled then return { "XP/rep bars: off" } end
    local names = {}
    for _, id in ipairs(ns.TrackedReps()) do
        local f = ns.FactionByID(id)
        if f then
            local _, _, pct, maxed = ns.RepProgress(f)
            names[#names + 1] = f.name .. " (" .. (maxed and "" or (Percent(pct) .. " ")) .. ns.StandingLabel(f.reaction) .. ")"
        else
            names[#names + 1] = "faction " .. tostring(id) .. " (no data)"
        end
    end
    return {
        "XP/rep bars: " .. (Attached() and ("under the minimap, " .. math.floor(ns.BarsDrop() + 0.5) .. " px below it") or "moved (barsPos)")
            .. "; XP bar " .. (ns.XPBarWanted() and "shown" or "hidden") .. "; auto-add " .. (o.auto and "on" or "off"),
        "  tracking " .. #names .. "/" .. ns.MAX_REPS .. ": " .. (#names > 0 and table.concat(names, ", ") or "none"),
    }
end

---------------------------------------------------------------------------
-- Setup (PLAYER_LOGIN)
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event)
    if not ns.db then return end
    if event == "CHAT_MSG_COMBAT_FACTION_CHANGE" then chatGain = true end
    if event == "PLAYER_ENTERING_WORLD" then
        ns.LayoutBars()
        C_Timer.After(2, function() if ns.db then ns.LayoutBars() end end) -- ElvUI places its panels after us
    end
    ns.RequestBarsUpdate()
end)

function ns.InitBars()
    for i = 1, 1 + ns.MAX_REPS do CreateBar(i) end
    for _, e in ipairs({ "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION", "PLAYER_UPDATE_RESTING",
        "UPDATE_FACTION", "CHAT_MSG_COMBAT_FACTION_CHANGE", "ENABLE_XP_GAIN", "DISABLE_XP_GAIN",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    -- Follow the minimap and ElvUI's panels under it when they change size or show/hide
    local function Relayout() if ns.db then ns.LayoutBars() end end
    if type(Minimap) == "table" and Minimap.HookScript then pcall(Minimap.HookScript, Minimap, "OnSizeChanged", Relayout) end
    for _, name in ipairs(ns.BARS_STACK_BELOW) do
        local f = _G[name]
        if type(f) == "table" and f.HookScript then
            pcall(f.HookScript, f, "OnShow", Relayout)
            pcall(f.HookScript, f, "OnHide", Relayout)
        end
    end
    ns.LayoutBars()
    ns.UpdateBars()
    C_Timer.After(2, function() -- first look at every faction, once the game has them
        if not ns.db then return end
        ns.FullRepScan()
        ns.UpdateBars()
    end)
end
