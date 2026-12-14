local ADDON, ns = ...

--[[
  Utilities:
  - Flight timer: learns how long each flight-master route takes, then counts down.
  - Minimap button: opens the options; its tooltip lists your profession cooldowns.
  - Profession cooldown button: its own icon, glowing, while a cooldown is ready.
  Nothing here runs every frame except while you're actually flying.
]]

local function U() return ns.db.utilities end

function ns.FormatDuration(sec)
    sec = math.max(0, math.floor(sec + 0.5))
    if sec >= 3600 then
        return ("%dh %02dm"):format(math.floor(sec / 3600), math.floor(sec % 3600 / 60))
    end
    return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end

---------------------------------------------------------------------------
-- Flight timer
---------------------------------------------------------------------------
local flight = { pending = nil, active = false }
local bar
local watcher = CreateFrame("Frame")
local FLIGHT_SAMPLES = 5 -- learned time is an average of the last few flights

local function CurrentNodeName()
    if NumTaxiNodes and TaxiNodeGetType and TaxiNodeName then
        for i = 1, NumTaxiNodes() do
            if TaxiNodeGetType(i) == "CURRENT" then return TaxiNodeName(i) end
        end
    end
end

local function RouteKey(from, to) return from .. " -> " .. to end

local function ShortName(name) return (name or "?"):match("^([^,]+)") or name end

local function CreateFlightBar()
    bar = CreateFrame("StatusBar", "ForeverBuffsAndProcsFlightBar", ns.flightAnchor, "BackdropTemplate")
    bar:SetAllPoints(ns.flightAnchor)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(0.25, 0.6, 1)
    bar:SetMinMaxValues(0, 1)
    bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    bar:SetBackdropColor(0, 0, 0, 0.6)
    bar:SetBackdropBorderColor(0, 0, 0, 1)
    bar.left = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.left:SetPoint("LEFT", 6, 0)
    bar.left:SetPoint("RIGHT", -60, 0) -- room for the time, also with bigger text
    bar.left:SetJustifyH("LEFT")
    bar.left:SetWordWrap(false)
    bar.right = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.right:SetPoint("RIGHT", -6, 0)
    bar:Hide()
end

local function UpdateBar()
    local elapsed = GetTime() - flight.start
    if flight.learned then
        local left = flight.learned - elapsed
        bar:SetValue(math.min(elapsed / flight.learned, 1))
        bar.right:SetText(left > 0 and ns.FormatDuration(left) or "landing")
    else
        bar:SetValue(0)
        bar.right:SetText(ns.FormatDuration(elapsed) .. "|cff999999 new|r")
    end
end

local function FinishFlight()
    local duration = GetTime() - flight.start
    if flight.route and not flight.early and duration > 5 then
        local rec = ns.root.flights[flight.route]
        if rec then
            local n = math.min(rec.n, FLIGHT_SAMPLES - 1)
            rec.t = (rec.t * n + duration) / (n + 1)
            rec.n = n + 1
        else
            ns.root.flights[flight.route] = { t = duration, n = 1 }
        end
    end
    flight.active, flight.route, flight.early, flight.learned = false, nil, nil, nil
    bar:Hide()
end

local tick = 0
watcher:SetScript("OnUpdate", function(self, elapsed)
    tick = tick + elapsed
    if tick < 0.1 then return end
    tick = 0
    if flight.pending then
        if UnitOnTaxi("player") then
            local p = flight.pending
            flight.pending = nil
            flight.active, flight.start = true, GetTime()
            flight.route = RouteKey(p.from, p.to)
            local rec = ns.root.flights[flight.route]
            flight.learned = rec and rec.t or nil
            bar.left:SetText(ShortName(p.to))
            bar:Show()
        elseif GetTime() - flight.pending.time > 10 then
            flight.pending = nil -- the flight never started
        end
    end
    if flight.active then
        if UnitOnTaxi("player") then UpdateBar() else FinishFlight() end
    end
    if not flight.pending and not flight.active then self:Hide() end -- idle: no more updates
end)
watcher:Hide()

local function InitFlight()
    CreateFlightBar()
    if TakeTaxiNode then
        hooksecurefunc("TakeTaxiNode", function(index)
            if not ns.db or not U().flight then return end
            local to = TaxiNodeName and TaxiNodeName(index)
            local from = CurrentNodeName()
            if to and from then
                flight.pending = { from = from, to = to, time = GetTime() }
                watcher:Show()
            end
        end)
    end
    if TaxiRequestEarlyLanding then
        hooksecurefunc("TaxiRequestEarlyLanding", function() flight.early = true end)
    end
    -- The list beside the flight map
    local tf = CreateFrame("Frame")
    pcall(tf.RegisterEvent, tf, "TAXIMAP_OPENED")
    pcall(tf.RegisterEvent, tf, "TAXIMAP_CLOSED")
    tf:SetScript("OnEvent", function(_, event)
        if event == "TAXIMAP_OPENED" then
            if C_Timer then C_Timer.After(0, ns.ShowFlightMasterList) else ns.ShowFlightMasterList() end
        else
            ns.HideFlightMasterList()
        end
    end)
end

function ns.FlightRouteCount()
    local n = 0
    for _ in pairs(ns.root.flights) do n = n + 1 end
    return n
end

function ns.ForgetFlights()
    wipe(ns.root.flights)
    ns.Print("Forgot all learned flight times.")
    if ns.RefreshOptions then ns.RefreshOptions() end
    if ns.RefreshRouteWindow then ns.RefreshRouteWindow() end
end

-- Every timed route: { from, to, t, n }, sorted by start then destination
function ns.LearnedRoutes()
    local list = {}
    for key, rec in pairs(ns.root.flights) do
        local from, to = key:match("^(.-) %-> (.+)$")
        if from and type(rec) == "table" and rec.t then
            list[#list + 1] = { from = from, to = to, t = rec.t, n = rec.n or 1 }
        end
    end
    table.sort(list, function(a, b) if a.from ~= b.from then return a.from < b.from end return a.to < b.to end)
    return list
end

---------------------------------------------------------------------------
-- Learned routes window (/fbp flights, or Utilities > Flight timer > Learned routes)
---------------------------------------------------------------------------
local routeWin
local ROW_H, ROWS = 16, 22

local function MakeRouteWindow()
    local w = CreateFrame("Frame", "ForeverBuffsAndProcsRoutes", UIParent, "BasicFrameTemplateWithInset")
    w:SetSize(440, 470)
    w:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    w:SetFrameStrata("DIALOG")
    w:SetClampedToScreen(true)
    w:EnableMouse(true)
    w:SetMovable(true)
    w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", w.StartMoving)
    w:SetScript("OnDragStop", w.StopMovingOrSizing)
    w.title = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    w.title:SetPoint("TOP", w, "TOP", 0, -5)
    local fl = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fl:SetPoint("TOPLEFT", 14, -34)
    fl:SetText("Filter:")
    local box = CreateFrame("EditBox", nil, w, "InputBoxTemplate")
    box:SetSize(200, 20)
    box:SetPoint("LEFT", fl, "RIGHT", 10, 0)
    box:SetAutoFocus(false)
    box:SetScript("OnTextChanged", function() w.offset = 0; ns.RefreshRouteWindow() end)
    box:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    w.filter = box
    w.note = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    w.note:SetPoint("BOTTOMLEFT", 14, 12)
    w.note:SetWidth(410)
    w.note:SetJustifyH("LEFT")
    w.note:SetText("")
    w.note:Hide() -- 1.7.0: no explanatory text in the menus
    w.rows = {}
    for i = 1, ROWS do
        local left = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        left:SetPoint("TOPLEFT", 16, -62 - (i - 1) * ROW_H)
        left:SetWidth(320)
        left:SetJustifyH("LEFT")
        local right = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        right:SetPoint("TOPRIGHT", -16, -62 - (i - 1) * ROW_H)
        right:SetJustifyH("RIGHT")
        w.rows[i] = { left = left, right = right }
    end
    w.offset = 0
    w:EnableMouseWheel(true)
    w:SetScript("OnMouseWheel", function(self, delta)
        self.offset = math.max(0, math.min((self.total or 0) - ROWS, self.offset - delta * 3))
        ns.RefreshRouteWindow()
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "ForeverBuffsAndProcsRoutes") end
    -- Solid backing (1.3.1), so the game world doesn't show through the list. Painted after the
    -- menu skin, because ElvUI's frame skinning wipes the textures a frame owns.
    local solid = w:CreateTexture(nil, "BACKGROUND", nil, -8)
    solid:SetPoint("TOPLEFT", 2, -2)
    solid:SetPoint("BOTTOMRIGHT", -2, 2)
    rawset(solid, "fbpOwn", true)
    w.solid = solid
    if ns.SkinMenu then pcall(ns.SkinMenu, w) end
    local skin = ns.MenuSkin and ns.MenuSkin()
    local c = skin and skin.flat and skin.window or { 0.05, 0.05, 0.05 }
    solid:SetColorTexture(c[1], c[2], c[3], 1)
    solid:SetAlpha(1)
    solid:Show()
    w:Hide()
    return w
end

-- Lines: a gold header per starting point, then its destinations with time and flight count
local function RouteLines(filter)
    local lines, lastFrom = {}, nil
    filter = (filter or ""):lower()
    local count = 0
    for _, r in ipairs(ns.LearnedRoutes()) do
        if filter == "" or r.from:lower():find(filter, 1, true) or r.to:lower():find(filter, 1, true) then
            count = count + 1
            if r.from ~= lastFrom then
                lines[#lines + 1] = { left = "|cffffd100" .. r.from .. "|r", right = "" }
                lastFrom = r.from
            end
            lines[#lines + 1] = { left = "    to " .. r.to,
                right = ns.FormatDuration(r.t) .. " |cff888888(" .. r.n .. (r.n == 1 and " flight" or " flights") .. ")|r" }
        end
    end
    return lines, count
end
ns.RouteLines = RouteLines

function ns.RefreshRouteWindow()
    if not routeWin or not routeWin:IsShown() then return end
    local lines, count = RouteLines(routeWin.filter:GetText())
    routeWin.total = #lines
    routeWin.offset = math.max(0, math.min(routeWin.offset, #lines - ROWS))
    routeWin.title:SetText("Learned flight routes (" .. ns.FlightRouteCount() .. ")")
    for i, row in ipairs(routeWin.rows) do
        local l = lines[i + routeWin.offset]
        row.left:SetText(l and l.left or (i == 1 and count == 0 and "|cff888888No timed routes" ..
            (routeWin.filter:GetText() ~= "" and " match." or " yet. Fly a route once to time it.") .. "|r" or ""))
        row.right:SetText(l and l.right or "")
    end
end

function ns.ToggleRouteWindow()
    routeWin = routeWin or MakeRouteWindow()
    if routeWin:IsShown() then routeWin:Hide() return end
    routeWin.offset = 0
    routeWin:Show()
    ns.RefreshRouteWindow()
end
function ns.RouteWindow() return routeWin end

---------------------------------------------------------------------------
-- At a flight master: which routes from here are timed (green = not yet, worth flying for data)
---------------------------------------------------------------------------
local masterPanel

local function DestinationsHere()
    local here, list = nil, {}
    if not (NumTaxiNodes and TaxiNodeGetType and TaxiNodeName) then return nil, list end
    for i = 1, NumTaxiNodes() do
        local kind = TaxiNodeGetType(i)
        if kind == "CURRENT" then here = TaxiNodeName(i)
        elseif kind == "REACHABLE" then list[#list + 1] = TaxiNodeName(i) end
    end
    local out = {}
    for _, to in ipairs(list) do
        local rec = here and ns.root.flights[RouteKey(here, to)]
        out[#out + 1] = { to = to, t = rec and rec.t }
    end
    -- not timed first, then by name
    table.sort(out, function(a, b)
        if (a.t == nil) ~= (b.t == nil) then return a.t == nil end
        return a.to < b.to
    end)
    return here, out
end
ns.FlightDestinationsHere = DestinationsHere

function ns.ShowFlightMasterList()
    if not ns.db or not U().flight or not U().flightMasterList then
        if masterPanel then masterPanel:Hide() end
        return
    end
    local here, dests = DestinationsHere()
    if not here or #dests == 0 then return end
    if not masterPanel then
        masterPanel = CreateFrame("Frame", "ForeverBuffsAndProcsFlightMasterList", UIParent, "BackdropTemplate")
        masterPanel:SetFrameStrata("DIALOG")
        masterPanel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        masterPanel:SetBackdropColor(0.05, 0.05, 0.05, 0.9)
        masterPanel:SetBackdropBorderColor(0, 0, 0, 1)
        masterPanel.title = masterPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        masterPanel.title:SetPoint("TOPLEFT", 8, -6)
        masterPanel.text = masterPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        masterPanel.text:SetPoint("TOPLEFT", 8, -24)
        masterPanel.text:SetJustifyH("LEFT")
        masterPanel.text:SetSpacing(2)
    end
    local untimed, lines = 0, {}
    for _, d in ipairs(dests) do
        if d.t then
            lines[#lines + 1] = "|cff999999" .. ShortName(d.to) .. "  " .. ns.FormatDuration(d.t) .. "|r"
        else
            untimed = untimed + 1
            lines[#lines + 1] = "|cff55ff55" .. ShortName(d.to) .. "  (not timed yet)|r"
        end
    end
    masterPanel.title:SetText("Flight times from " .. ShortName(here) .. ": " .. untimed .. " to learn")
    masterPanel.text:SetText(table.concat(lines, "\n"))
    masterPanel:SetSize(260, 32 + #lines * 14)
    masterPanel:ClearAllPoints()
    local map = (TaxiFrame and TaxiFrame.IsShown and TaxiFrame:IsShown() and TaxiFrame)
        or (FlightMapFrame and FlightMapFrame.IsShown and FlightMapFrame:IsShown() and FlightMapFrame)
    if map then masterPanel:SetPoint("TOPLEFT", map, "TOPRIGHT", 4, 0)
    else masterPanel:SetPoint("LEFT", UIParent, "CENTER", 220, 0) end
    if ns.ApplyMenuFont then ns.ApplyMenuFont(masterPanel) end
    masterPanel:Show()
end

function ns.HideFlightMasterList() if masterPanel then masterPanel:Hide() end end
function ns.FlightMasterPanel() return masterPanel end

-- Shown while positions are unlocked, so the bar can be placed
function ns.UpdateFlightPreview()
    if not bar or flight.active then return end
    if ns.unlocked and U().flight then
        bar.left:SetText("Flight timer")
        bar.right:SetText("1:23")
        bar:SetValue(0.4)
        bar:Show()
    else
        bar:Hide()
    end
end

function ns.DescribeFlight()
    if flight.active then
        return ("flying %s, %s learned"):format(flight.route or "?", flight.learned and ns.FormatDuration(flight.learned) or "not")
    end
    return ("not flying, %d routes learned"):format(ns.FlightRouteCount())
end

---------------------------------------------------------------------------
-- Profession cooldowns
---------------------------------------------------------------------------
local function CharData()
    local c = ns.root.chars[ns.charKey]
    if not c then
        c = { seen = {}, expiry = {} }
        ns.root.chars[ns.charKey] = c
    end
    return c
end

local function EntrySpells(entry)
    return entry.spells or (entry.spell and { entry.spell }) or {}
end

function ns.IsTradeCDLearned(entry)
    if entry.item then return C_Item.GetItemCount(entry.item) > 0 end
    if entry.talent then -- Legacy talent: only while specced into it
        for _, id in ipairs(EntrySpells(entry)) do
            if IsPlayerSpell and IsPlayerSpell(id) then return true end
        end
        return false
    end
    if CharData().seen[entry.key] then return true end
    for _, id in ipairs(EntrySpells(entry)) do
        if IsPlayerSpell and IsPlayerSpell(id) then return true end
    end
    return false
end

function ns.IsTradeCDTracked(key)
    local v = U().cds[key]
    if v ~= nil then return v end
    for _, e in ipairs(ns.TRADE_CDS) do
        if e.key == key then return e.default ~= false end
    end
    return true
end

function ns.SetTradeCDTracked(key, on)
    U().cds[key] = on and true or false
    ns.UpdateTradeCooldowns()
end

-- Seconds until ready (0 = ready).
-- 1. The game's own cooldown, when it reports one (exact).
-- 2. Otherwise the end time saved when you last crafted it on this character.
local function GameRemaining(entry)
    local now = GetTime()
    if entry.item then
        local start, duration = C_Container.GetItemCooldown(entry.item)
        if start and duration and duration > 2 then
            return math.max(0, math.min(duration, ns.CooldownStart(start) + duration - now))
        end
        return 0
    end
    local best = 0
    for _, id in ipairs(EntrySpells(entry)) do
        local info = C_Spell.GetSpellCooldown(id)
        if info and info.duration and not ns.IsSecret(info.duration) and info.duration > 2 then
            local left = math.min(info.duration, ns.CooldownStart(info.startTime) + info.duration - now)
            -- grouped transmutes share one cooldown: take the longest that's running
            if left > best then best = left end
        end
    end
    return best
end

function ns.TradeCDRemaining(entry)
    local left = GameRemaining(entry)
    if left > 0 then return left end
    local saved = CharData().expiry[entry.key]
    if saved and saved > time() then return saved - time() end
    return 0
end

-- Remember crafts made on this character (learned + when the cooldown ends)
local function OnCraftSucceeded(spellID)
    if ns.IsSecret(spellID) then return end
    for _, entry in ipairs(ns.TRADE_CDS) do
        for _, id in ipairs(EntrySpells(entry)) do
            if id == spellID then
                local c = CharData()
                c.seen[entry.key] = true
                local secs = entry.hours and entry.hours * 3600
                if not secs and GetSpellBaseCooldown then -- no length in Data.lua: the game's (ms)
                    local ok, ms = pcall(GetSpellBaseCooldown, id)
                    if ok and type(ms) == "number" and not ns.IsSecret(ms) and ms > 0 then secs = ms / 1000 end
                end
                c.expiry[entry.key] = secs and (time() + secs) or nil
                C_Timer.After(1, ns.UpdateTradeCooldowns)
                return
            end
        end
    end
end

---------------------------------------------------------------------------
-- Minimap button
---------------------------------------------------------------------------
local mm

-- Is the minimap square? (1.8.4) ElvUI and other square-minimap addons say so through the
-- GetMinimapShape() global, the same one minimap button libraries read.
function ns.MinimapIsSquare()
    if not GetMinimapShape then return false end
    local ok, shape = pcall(GetMinimapShape)
    return ok and shape == "SQUARE"
end

-- On the minimap's edge at the saved angle: around the circle, or along the four sides (and into
-- the corners) of a square minimap such as ElvUI's (1.8.4). Dragging sets the angle either way.
local function PositionMinimapButton()
    local angle = math.rad(U().minimapAngle or 225)
    local half = Minimap:GetWidth() / 2
    local c, s = math.cos(angle), math.sin(angle)
    local x, y
    if ns.MinimapIsSquare() then
        local edge = half + 2 -- just over the square's edge, like ElvUI's own buttons
        local scale = edge / math.max(math.abs(c), math.abs(s))
        x, y = c * scale, s * scale
    else
        local radius = half + 5
        x, y = c * radius, s * radius
    end
    mm:ClearAllPoints()
    mm:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function MinimapTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("ForeverBuffsAndProcs")
    local any = false
    for _, entry in ipairs(ns.TRADE_CDS) do
        if ns.IsTradeCDLearned(entry) and ns.IsTradeCDTracked(entry.key) then
            any = true
            local left = ns.TradeCDRemaining(entry)
            if left <= 0 then
                GameTooltip:AddDoubleLine(ns.TradeCDName(entry), "Ready", 1, 1, 1, 0.3, 1, 0.3)
            else
                GameTooltip:AddDoubleLine(ns.TradeCDName(entry), ns.FormatDuration(left), 1, 1, 1, 1, 0.82, 0)
            end
        end
    end
    if not any then GameTooltip:AddLine("No profession cooldowns learned.", 0.6, 0.6, 0.6) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Left-click: options   Right-click: utilities", 0.3, 1, 0.3)
    GameTooltip:AddLine("Drag to move around the minimap", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function CreateMinimapButton()
    mm = CreateFrame("Button", "ForeverBuffsAndProcsMinimapButton", Minimap)
    mm:SetSize(31, 31)
    mm:SetFrameStrata("MEDIUM")
    mm:SetFrameLevel(8)
    mm:RegisterForClicks("AnyUp")
    mm:RegisterForDrag("LeftButton")
    mm:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local bg = mm:CreateTexture(nil, "BACKGROUND")
    mm.bg = bg
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)
    mm.icon = mm:CreateTexture(nil, "ARTWORK")
    mm.icon:SetTexture(ns.MINIMAP_ICON)
    mm.icon:SetSize(17, 17)
    mm.icon:SetPoint("TOPLEFT", 7, -6)
    local border = mm:CreateTexture(nil, "OVERLAY")
    mm.ring = border
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    mm:SetScript("OnEnter", MinimapTooltip)
    mm:SetScript("OnLeave", GameTooltip_Hide)
    mm:SetScript("OnClick", function(_, button)
        if button == "RightButton" then ns.ShowOptionsPage("utilities") else ns.ToggleOptions() end
    end)
    mm:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            U().minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
            PositionMinimapButton()
        end)
    end)
    mm:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
end

function ns.UpdateTradeCooldowns()
    if not mm or not ns.db then return end
    -- (also updates the profession cooldown button, at the end)
    mm:SetShown(U().minimap)
    PositionMinimapButton()
    local ready = false
    for _, entry in ipairs(ns.TRADE_CDS) do
        if ns.IsTradeCDTracked(entry.key) and ns.IsTradeCDLearned(entry) and ns.TradeCDRemaining(entry) <= 0 then
            ready = true
            break
        end
    end
    ns.tradeCDReady = ready -- (no minimap glow since 1.1.5: the profession cooldown button shows it)
    ns.UpdateTradeButton()
end

function ns.TradeCDName(entry)
    if entry.label then return entry.label end
    if entry.item then return C_Item.GetItemNameByID(entry.item) or entry.fallback end
    return ns.SpellName(EntrySpells(entry)[1]) or entry.fallback
end

function ns.TradeCDIcon(entry)
    if entry.item then return C_Item.GetItemIconByID(entry.item) end
    return ns.SpellTexture(EntrySpells(entry)[1])
end

---------------------------------------------------------------------------
-- Profession cooldown button (1.1.0): an icon of its own while a cooldown is ready
---------------------------------------------------------------------------
local cdButton

-- Tracked, learned and ready, in Data.lua order
local function ReadyEntries()
    local list = {}
    for _, entry in ipairs(ns.TRADE_CDS) do
        if ns.IsTradeCDTracked(entry.key) and ns.IsTradeCDLearned(entry) and ns.TradeCDRemaining(entry) <= 0 then
            list[#list + 1] = entry
        end
    end
    return list
end
ns.ReadyTradeCDs = ReadyEntries

-- What a click does: cast the craft as a spell, or /use an item.
-- Returns macro, spellID, itemID, spell (the "spell" attribute: the craft's name).
-- Not a "/cast <name>" macro (1.8.2 fix): /cast tries an ITEM of that name first, and Mooncloth is both
-- the craft and the cloth it makes, so with Mooncloth known to the client the click "used" the cloth and
-- crafted nothing. The secure button's spell action casts by name with no item lookup.
local function CastAction(entry)
    if entry.item then return "/use item:" .. entry.item, nil, entry.item end
    local spells = EntrySpells(entry)
    for _, id in ipairs(spells) do
        if IsPlayerSpell and IsPlayerSpell(id) then
            local name = ns.SpellName(id)
            if name then return nil, id, nil, name end
        end
    end
    -- Crafted before on this character but the game doesn't list the recipe as a known spell: try anyway
    if CharData().seen[entry.key] and not entry.talent then
        for _, id in ipairs(spells) do
            local name = ns.SpellName(id)
            if name then return nil, id, nil, name end
        end
    end
end

local AddReadyGlow = function(b) return ns.AddReadyGlow(b) end -- moved to Buffs.lua (1.8.4), shared

-- Crafting (1.8.4 fix): in this client a profession craft can't be cast by name ("/cast Mooncloth", or
-- the secure button's spell action, both did nothing, even at a Moonwell with the window open). The
-- game crafts through C_TradeSkillUI.CraftRecipe, like the window's Create button, which needs the
-- profession window open. So a craft's click runs that from the button's OnClick (a real mouse click).
local craftID, readyEntry -- the craft the button makes now (nil = the secure action does it), and its entry
function ns.CraftIDForTest() return craftID end

function ns.CanCraftRecipes()
    return C_TradeSkillUI ~= nil and C_TradeSkillUI.CraftRecipe ~= nil
end

-- Is this entry's profession window open and loaded? (true / false, or nil when the game can't tell)
local function WindowReady(entry)
    local T = C_TradeSkillUI
    if T.IsTradeSkillReady then
        local ok, ready = pcall(T.IsTradeSkillReady)
        if ok and ready == false then return false end
    end
    if entry and entry.skillLine and T.GetTradeSkillLine then
        local ok, line = pcall(T.GetTradeSkillLine)
        if ok and type(line) == "number" and line ~= entry.skillLine then return false end -- another profession
    end
    return true
end

local function DoCraft(id, entry)
    local name = entry and ns.TradeCDName(entry) or tostring(id)
    local ok, err = pcall(C_TradeSkillUI.CraftRecipe, id, 1)
    if not ok then
        ns.Print(("Couldn't make %s: %s"):format(name, tostring(err)))
        return false
    end
    return true
end

-- Opening the window itself (1.8.4): when it isn't open, the click opens it (C_TradeSkillUI.OpenTradeSkill)
-- and the craft follows as soon as it has loaded (the events below, or a short poll). If the game
-- won't let that later craft through, the chat line asks for one more click.
local PENDING_FOR = 6 -- seconds the opened window has to load
local pending -- { id, entry, until }
local function TryPending()
    if not pending then return end
    if GetTime() > pending.untilT then
        ns.Print(("Your %s window didn't open in time: click again to make %s."):format(pending.entry.profession, ns.TradeCDName(pending.entry)))
        pending = nil
        return
    end
    if InCombatLockdown() or not WindowReady(pending.entry) then return false end
    local p = pending
    pending = nil
    if not DoCraft(p.id, p.entry) then
        ns.Print(("Your %s window is open: click again to make %s."):format(p.entry.profession, ns.TradeCDName(p.entry)))
    end
    return true
end
do
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED" }) do
        pcall(f.RegisterEvent, f, e)
    end
    f:SetScript("OnEvent", TryPending)
end
local function Poll()
    if not pending then return end
    if TryPending() == false and pending then C_Timer.After(0.5, Poll) end
end

function ns.CraftTradeCD(id, entry)
    if not (id and ns.CanCraftRecipes()) or InCombatLockdown() then return false end
    local T = C_TradeSkillUI
    local name = entry and ns.TradeCDName(entry) or tostring(id)
    local prof = entry and entry.profession or "profession"
    if not WindowReady(entry) then
        if entry and entry.skillLine and T.OpenTradeSkill then
            local ok = pcall(T.OpenTradeSkill, entry.skillLine)
            if ok then
                pending = { id = id, entry = entry, untilT = GetTime() + PENDING_FOR }
                C_Timer.After(0.5, Poll)
                return true
            end
        end
        ns.Print(("Open your %s window, then click again to make %s."):format(prof, name))
        return false
    end
    return DoCraft(id, entry)
end
function ns.TradeCraftPending() return pending end

function ns.UpdateTradeButton()
    if not cdButton or not ns.db then return end
    ns.RunOutOfCombat("tradeButton", function()
        local size = ns.IconSize("trade")
        ns.tradeAnchor:SetSize(size, size)
        cdButton:SetSize(size, size)
        cdButton:ClearAllPoints()
        cdButton:SetPoint("CENTER", ns.tradeAnchor, "CENTER")
        local on = U().cdButton
        local ready = on and ReadyEntries() or {}
        local e = ready[1]
        if not e and not (on and ns.unlocked) then
            cdButton.readyAnim:Stop(); cdButton.readyGlow:Hide()
            cdButton:Hide()
            return
        end
        local need
        if e then
            local macro, spellID, itemID, spell = CastAction(e)
            local others = {}
            for i = 2, #ready do others[#others + 1] = ns.TradeCDName(ready[i]) end
            local craft = spell and e.profession and ns.CanCraftRecipes() and spellID or nil
            local tip = craft and ("Ready! Click to make it (opens your " .. e.profession .. " window).")
                or (macro or spell) and ("Ready! Click to make it now.") or "Ready! Open your profession to make it."
            if #others > 0 then tip = tip .. "\nAlso ready: " .. table.concat(others, ", ") end
            if craft then spell = nil end -- crafted from OnClick, not by the secure spell action
            need = {
                macro = macro, spell = spell, info = (not macro and not spell and not craft) or nil, spellID = (not craft) and spellID or nil,
                itemID = itemID,
                texture = ns.TradeCDIcon(e) or ns.MINIMAP_ICON,
                count = #ready > 1 and #ready or nil,
                label = "|cff55ff55Ready|r", tip = tip, key = "trade_" .. e.key,
            }
        else -- moving frames: a preview so the box can be placed
            need = { info = true, texture = ns.MINIMAP_ICON, tip = "Profession cooldowns (shows when one is ready)" }
        end
        ns.ApplyReminderButton(cdButton, need)
        craftID = e and e.profession and ns.CanCraftRecipes() and (select(2, CastAction(e))) or nil
        if craftID then cdButton:SetAttribute("type", nil) end
        cdButton.border:SetAlpha(0) -- not "missing": the gold glow says ready
        cdButton.icon:SetDesaturated(not e)
        cdButton.readyEntry = e
        readyEntry = e
        local glow = e and U().cdButtonGlow
        cdButton.readyGlow:SetShown(glow and true or false)
        if glow then cdButton.readyAnim:Play() else cdButton.readyAnim:Stop() end
    end)
end

-- For /fbp debug (1.8.4): is the minimap button there, shown, and where?
function ns.DescribeMinimapButton()
    if not mm then return "not created (an error at login? see the line above it in your error log)" end
    local parent = mm:GetParent()
    local pname = parent and parent.GetName and parent:GetName() or "?"
    local x, y = mm:GetCenter()
    return ("setting %s, %s, %s minimap, parent %s (%s), angle %d, at %s"):format(
        tostring(U().minimap), mm:IsShown() and "shown" or "hidden", ns.MinimapIsSquare() and "square" or "round", tostring(pname),
        parent and parent.IsShown and (parent:IsShown() and "shown" or "hidden") or "?",
        math.floor(U().minimapAngle or 225),
        x and ("%d, %d"):format(math.floor(x), math.floor(y)) or "nowhere")
end

function ns.DescribeTradeButton()
    if not U().cdButton then return "off" end
    local ready = ReadyEntries()
    if #ready == 0 then return "hidden (nothing ready)" end
    local names = {}
    for _, e in ipairs(ready) do names[#names + 1] = ns.TradeCDName(e) end
    local macro, spellID, _, spell = CastAction(ready[1])
    local e = ready[1]
    local click = (spell and e.profession and ns.CanCraftRecipes()) and (" (click crafts " .. spell .. ", recipe " .. tostring(spellID)
            .. "; opens the " .. e.profession .. " window if needed)")
        or spell and (" (click casts " .. spell .. ")") or macro and (" (click: " .. macro .. ")") or " (no click: spell not found)"
    return "SHOW " .. table.concat(names, ", ") .. click
end

---------------------------------------------------------------------------
-- Setup and events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, unit, _, spellID)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        OnCraftSucceeded(spellID)
    elseif not InCombatLockdown() then
        ns.UpdateTradeCooldowns() -- cooldown / bag changes, out of combat only
    end
end)

function ns.InitUtilities()
    InitFlight()
    CreateMinimapButton()
    cdButton = ns.CreateReminderButton("ForeverBuffsAndProcsTradeCDButton", ns.tradeAnchor)
    AddReadyGlow(cdButton)
    ns.tradeButtons = { cdButton }
    ns.tradeCDButton = cdButton
    cdButton:HookScript("OnClick", function(self)
        if craftID then ns.CraftTradeCD(craftID, readyEntry) end
    end)
    if ns.SkinIconButton then ns.SkinIconButton(cdButton) end
    if RegisterStateDriver then RegisterStateDriver(ns.tradeAnchor, "visibility", "[combat][@player,dead] hide; show") end
    ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    ev:RegisterEvent("BAG_UPDATE_COOLDOWN")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    pcall(ev.RegisterEvent, ev, "TRADE_SKILL_SHOW")
    ev:RegisterEvent("SPELLS_CHANGED") -- a Legacy talent learned or respecced away
    -- Cooldowns run out without any event: check now and then (cheap, out of combat only)
    C_Timer.NewTicker(30, function()
        if not InCombatLockdown() then ns.UpdateTradeCooldowns() end
    end)
    ns.UpdateTradeCooldowns()
end

function ns.DescribeTradeCooldowns()
    local parts = {}
    for _, entry in ipairs(ns.TRADE_CDS) do
        if ns.IsTradeCDLearned(entry) then
            local left = ns.TradeCDRemaining(entry)
            parts[#parts + 1] = ns.TradeCDName(entry) .. "=" .. (left <= 0 and "ready" or ns.FormatDuration(left))
        end
    end
    return #parts > 0 and table.concat(parts, ", ") or "none learned"
end

---------------------------------------------------------------------------
-- New version notice (1.8.2). Addons can't go online, so copies of the addon tell each other
-- their version with hidden addon messages to the guild and the group. Hearing a higher one:
-- one chat line, remembered (root.newestVersion) so it's said again at login until you update.
-- Switch: utilities.versionCheck (General tab).
---------------------------------------------------------------------------
local VERSION_PREFIX = "FBPVersion"
local lastSent = {}   -- [channel] = GetTime(): at most once a minute per channel
local told = nil      -- the newest version already announced this session

-- "1.8.10" > "1.8.9": compares numbers, part by part
function ns.CompareVersions(a, b)
    local pa, pb = {}, {}
    for n in tostring(a or ""):gmatch("%d+") do pa[#pa + 1] = tonumber(n) end
    for n in tostring(b or ""):gmatch("%d+") do pb[#pb + 1] = tonumber(n) end
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x > y and 1 or -1 end
    end
    return 0
end

local function Tell(newer)
    if told and ns.CompareVersions(newer, told) <= 0 then return end
    told = newer
    ns.Print("A newer version of ForeverBuffsAndProcs is out (" .. newer .. ", you have " .. ns.Version() .. "). Get it on CurseForge.")
end

local function SendVersion(channel)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    if lastSent[channel] and GetTime() - lastSent[channel] < 60 then return end
    lastSent[channel] = GetTime()
    pcall(C_ChatInfo.SendAddonMessage, VERSION_PREFIX, "V:" .. ns.Version(), channel)
end

local function GroupChannel()
    if IsInGroup and IsInGroup(LE_PARTY_CATEGORY_INSTANCE or 2) then return "INSTANCE_CHAT" end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
end

function ns.AnnounceVersion()
    if not (ns.db and ns.db.utilities.versionCheck) then return end
    if IsInGuild and IsInGuild() then SendVersion("GUILD") end
    local g = GroupChannel()
    if g then SendVersion(g) end
end

-- A version heard from someone else (or a test)
function ns.HearVersion(version, channel)
    if not (ns.db and ns.db.utilities.versionCheck) or ns.IsSecret(version) then return end
    local cmp = ns.CompareVersions(version, ns.Version())
    if cmp > 0 then
        if ns.CompareVersions(version, ns.root.newestVersion) > 0 then ns.root.newestVersion = version end
        Tell(version)
    elseif cmp < 0 and channel then
        SendVersion(channel) -- they're behind: tell them ours (once a minute)
    end
end

function ns.InitVersionCheck()
    told = nil -- a new session
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, VERSION_PREFIX) end
    -- Still not updated since we last heard of a newer one: say so again
    if ns.root.newestVersion and ns.CompareVersions(ns.root.newestVersion, ns.Version()) <= 0 then ns.root.newestVersion = nil end
    if ns.root.newestVersion and ns.db.utilities.versionCheck then Tell(ns.root.newestVersion) end
    local ev = CreateFrame("Frame")
    pcall(ev.RegisterEvent, ev, "CHAT_MSG_ADDON")
    pcall(ev.RegisterEvent, ev, "GROUP_ROSTER_UPDATE")
    ev:SetScript("OnEvent", function(_, event, prefix, msg, channel, sender)
        if not ns.db then return end
        if event == "GROUP_ROSTER_UPDATE" then ns.AnnounceVersion() return end
        if prefix ~= VERSION_PREFIX or ns.IsSecret(msg) or type(msg) ~= "string" then return end
        local v = msg:match("^V:([%d%.]+)$")
        if v then ns.HearVersion(v, channel) end
    end)
    C_Timer.After(10, ns.AnnounceVersion) -- after the guild roster has loaded
end
