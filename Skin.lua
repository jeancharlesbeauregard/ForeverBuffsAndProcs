local ADDON, ns = ...

--[[
  Visual style: "blizzard" (default look) or "minimal" (ElvUI-like: square icons cropped
  tight with a 1-pixel black edge, flat bars, outlined text). "auto" picks minimal when
  ElvUI is loaded. With ElvUI loaded, its own bar texture and font are used.
]]

local FLAT = "Interface\\Buttons\\WHITE8x8"
local state = {} -- per object: our extra textures and its original look

function ns.ElvUILoaded()
    if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded("ElvUI") and true or false end
    return IsAddOnLoaded and IsAddOnLoaded("ElvUI") and true or false
end

function ns.IsMinimal()
    local style = ns.db and ns.db.style or "auto"
    if style == "auto" then return ns.ElvUILoaded() end
    return style == "minimal"
end

-- Bar texture and font: ElvUI's when available
function ns.Media()
    local tex, font = FLAT, STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    if ElvUI then
        local ok, E = pcall(function() return unpack(ElvUI) end)
        if ok and type(E) == "table" and type(E.media) == "table" then
            tex = E.media.normTex or tex
            font = E.media.normFont or font
        end
    end
    return tex, font
end

local function St(obj)
    local s = state[obj]
    if not s then
        s = {}
        state[obj] = s
    end
    return s
end

-- Font strings: outlined media font in minimal style, the original font object otherwise
local function SkinFont(fs, size)
    if type(fs) ~= "table" then return end
    local s = St(fs)
    if s.fontObject == nil then s.fontObject = fs:GetFontObject() or false end
    if ns.IsMinimal() then
        local _, font = ns.Media()
        fs:SetFont(font, size, "OUTLINE")
    elseif s.fontObject then
        fs:SetFontObject(s.fontObject)
    end
end

-- A square icon button (buff reminders, demon button and its list)
function ns.SkinIconButton(b)
    local s = St(b)
    if not s.edge then
        s.edge = b:CreateTexture(nil, "BACKGROUND")
        s.edge:SetColorTexture(0, 0, 0, 1)
        s.edge:SetAllPoints()
    end
    local minimal = ns.IsMinimal()
    s.edge:SetShown(minimal)
    -- Durability (1.8.4): a yellow or red edge in Minimal (the glow in Blizzard)
    if b.alertLevel == "red" then s.edge:SetColorTexture(0.9, 0.1, 0.1, 1)
    elseif b.alertLevel == "yellow" then s.edge:SetColorTexture(1, 0.82, 0, 1)
    else s.edge:SetColorTexture(0, 0, 0, 1) end
    b.icon:ClearAllPoints()
    if minimal then
        b.icon:SetPoint("TOPLEFT", 1, -1)
        b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    else
        b.icon:SetAllPoints()
        b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    end
    if type(b.border) == "table" then b.border:SetShown(not minimal) end -- the red Blizzard glow on buff reminders
    SkinFont(b.count, 12)
    SkinFont(b.label, 9)
    SkinFont(b.center, 10)
end

-- Supply counters: plain icons. Since 1.8.4 only durability glows: "yellow" at 50% or less, "red" at 25%
-- or less (red also tints the icon). Blizzard style: the glow; Minimal: the edge. level = nil/false for
-- none (true still means red).
function ns.SetIconAlert(b, level)
    if level == true then level = "red" end
    b.alertLevel = level or nil
    b.critical = level == "red"
    b.icon:SetVertexColor(1, level == "red" and 0.45 or 1, level == "red" and 0.45 or 1)
    if type(b.border) == "table" then
        if level == "yellow" then b.border:SetVertexColor(1, 0.82, 0, 0.9) else b.border:SetVertexColor(1, 0.25, 0.25, 0.8) end
        b.border:SetAlpha(level and 1 or 0)
    end
    ns.SkinIconButton(b)
end

-- Flight timer bar
function ns.SkinFlightBar(bar)
    if not bar then return end
    local tex = ns.IsMinimal() and (ns.Media()) or "Interface\\TargetingFrame\\UI-StatusBar"
    bar:SetStatusBarTexture(tex)
    -- Text grows with the bar's height (Movers > Bar height); 11 at the default 18 px
    local h = (ns.db and ns.db.flightHeight) or 18
    local size = math.max(9, math.min(28, math.floor(h * 0.6 + 0.5)))
    for _, fs in ipairs({ bar.left, bar.right }) do
        SkinFont(fs, size)
        if not ns.IsMinimal() and h ~= 18 and fs.GetFont then
            local file, _, flags = fs:GetFont()
            if file then fs:SetFont(file, size, flags) end
        end
    end
end

-- Minimap button: round in both styles, like other minimap buttons.
-- Blizzard: gold tracking ring around a round icon. Minimal: round icon with a thin dark edge.
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local function Round(owner, tex)
    if not owner.CreateMaskTexture or not tex.AddMaskTexture then return end
    local m = owner:CreateMaskTexture()
    m:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(tex)
    tex:AddMaskTexture(m)
end

function ns.SkinMinimapButton(mm)
    if not mm then return end
    local s = St(mm)
    if not s.edge then
        s.edge = mm:CreateTexture(nil, "BACKGROUND")
        s.edge:SetColorTexture(0, 0, 0, 1)
        s.edge:SetAllPoints()
        Round(mm, s.edge)
        Round(mm, mm.icon)
        -- round highlight in both styles
        mm:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    end
    -- The classic gold ring shows in every style unless turned off; then Minimal uses a thin dark edge
    local ringOn = not (ns.db.utilities and ns.db.utilities.minimapRing == false)
    local minimal = ns.IsMinimal() and not ringOn
    s.edge:SetShown(minimal)
    mm.bg:SetShown(not minimal)
    mm.ring:SetShown(not minimal)
    mm.icon:ClearAllPoints()
    mm.icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    if minimal then
        mm:SetSize(24, 24)
        mm.icon:SetPoint("TOPLEFT", 1, -1)
        mm.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    else
        mm:SetSize(31, 31)
        mm.icon:SetSize(17, 17)
        mm.icon:SetPoint("TOPLEFT", 7, -6)
    end
end

-- Re-apply the style everywhere
function ns.ApplyStyle()
    if not ns.db then return end
    for _, b in ipairs(ns.buffButtons or {}) do ns.SkinIconButton(b) end
    for _, b in ipairs(ns.trinketButtons or {}) do ns.SkinIconButton(b) end
    for _, b in ipairs(ns.demonButtons or {}) do ns.SkinIconButton(b) end
    for _, b in ipairs(ns.tradeButtons or {}) do ns.SkinIconButton(b) end
    for _, b in ipairs(ns.reagentButtons or {}) do ns.SkinIconButton(b) end
    ns.SkinFlightBar(_G.ForeverBuffsAndProcsFlightBar)
    ns.SkinMinimapButton(_G.ForeverBuffsAndProcsMinimapButton)
    for _, b in ipairs(ns.counterButtons or {}) do ns.SkinIconButton(b) end
    for _, b in ipairs(ns.cooldownButtons or {}) do ns.SkinIconButton(b) end
    if ns.LayoutBars then ns.LayoutBars() end -- XP/rep bars: texture and font follow the style
    if ns.LayoutProcs then ns.LayoutProcs() end -- proc icons restyle during layout
    if ns.UpdateTradeCooldowns then ns.UpdateTradeCooldowns() end
end
