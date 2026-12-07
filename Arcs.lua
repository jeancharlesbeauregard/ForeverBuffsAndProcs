local ADDON, ns = ...

--[[
  Spell arcs: Blizzard's spell-activation overlays (the big glowing shapes beside and above your
  character) shown with each proc.

  Auras are hidden from addons in combat, so we can't show an arc ourselves when a proc happens.
  Instead each arc texture is a child of the proc icon's bar: the game shows and hides that bar
  with the aura (and its stack count), and a child is only visible while its parent is. The arc
  is only anchored to the middle of the screen. Execute-style procs fade, and the arcs with them.

  Textures are game files (ns.ARC_TEXTURES); layouts follow SpellActivationOverlay's.
]]

local BASE_LONG, BASE_SHORT = 256 * 0.8, 128 * 0.8 -- SpellActivationOverlay's default arc size

-- location + how the texture is turned
local POSITIONS = {
    LEFT = { at = "LEFT" }, RIGHT = { at = "RIGHT" }, TOP = { at = "TOP" }, BOTTOM = { at = "BOTTOM" },
    ["LEFT (FLIPPED)"] = { at = "LEFT", h = true },
    ["RIGHT (FLIPPED)"] = { at = "RIGHT", h = true },
    ["TOP (FLIPPED)"] = { at = "TOP", v = true },
    ["BOTTOM (FLIPPED)"] = { at = "BOTTOM", v = true },
    ["LEFT (VFLIPPED)"] = { at = "LEFT", v = true },
    ["RIGHT (VFLIPPED)"] = { at = "RIGHT", v = true },
    ["TOP (HFLIPPED)"] = { at = "TOP", h = true },
    ["BOTTOM (HFLIPPED)"] = { at = "BOTTOM", h = true },
    ["LEFT (180)"] = { at = "LEFT", h = true, v = true },
    ["RIGHT (180)"] = { at = "RIGHT", h = true, v = true },
    ["TOP (180)"] = { at = "TOP", h = true, v = true },
    ["BOTTOM (180)"] = { at = "BOTTOM", h = true, v = true },
    ["LEFT (CW)"] = { at = "LEFT", cw = 1 }, ["LEFT (CCW)"] = { at = "LEFT", cw = -1 },
    ["RIGHT (CW)"] = { at = "RIGHT", cw = 1 }, ["RIGHT (CCW)"] = { at = "RIGHT", cw = -1 },
    ["TOP (CW)"] = { at = "TOP", cw = 1 }, ["TOP (CCW)"] = { at = "TOP", cw = -1 },
    ["BOTTOM (CW)"] = { at = "BOTTOM", cw = 1 }, ["BOTTOM (CCW)"] = { at = "BOTTOM", cw = -1 },
}

-- "Left + Right (Flipped)" -> { "LEFT", "RIGHT (FLIPPED)" }
local function SplitPositions(pos)
    local list = {}
    for part in string.gmatch(pos or "", "[^%+]+") do
        part = part:match("^%s*(.-)%s*$"):upper()
        if POSITIONS[part] then list[#list + 1] = part end
    end
    return list
end
ns.SplitArcPositions = SplitPositions

local anchor = CreateFrame("Frame", "ForeverBuffsAndProcsArcAnchor", UIParent)
anchor:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
anchor:SetSize(BASE_LONG, BASE_LONG)
ns.arcAnchor = anchor

local owners = {}   -- bars that carry arcs (in creation order)
local previews = {} -- arc textures shown while frames are unlocked
ns.arcPreviews = previews

local function Scale() return (ns.db and ns.db.procArcScale) or 1 end

-- Texture coordinates, size and point of one arc
local function PlaceArc(tex, arc, posKey)
    local info = POSITIONS[posKey]
    local s = Scale() * (arc.scale or 1)
    local long, short = BASE_LONG * Scale(), BASE_SHORT * Scale()
    local out = (arc.outer or 0) * short * (arc.scale or 1)

    if info.cw and info.cw > 0 then
        tex:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
    elseif info.cw and info.cw < 0 then
        tex:SetTexCoord(1, 0, 0, 0, 1, 1, 0, 1)
    else
        local l, r, t, b = 0, 1, 0, 1
        if info.h then l, r = 1, 0 end
        if info.v then t, b = 1, 0 end
        tex:SetTexCoord(l, r, t, b)
    end

    tex:ClearAllPoints()
    if info.at == "LEFT" then
        tex:SetSize(BASE_SHORT * s, BASE_LONG * s)
        tex:SetPoint("RIGHT", anchor, "LEFT", -out, 0)
    elseif info.at == "RIGHT" then
        tex:SetSize(BASE_SHORT * s, BASE_LONG * s)
        tex:SetPoint("LEFT", anchor, "RIGHT", out, 0)
    elseif info.at == "TOP" then
        tex:SetSize(BASE_LONG * s, BASE_SHORT * s)
        tex:SetPoint("BOTTOM", anchor, "TOP", 0, out)
    else
        tex:SetSize(BASE_LONG * s, BASE_SHORT * s)
        tex:SetPoint("TOP", anchor, "BOTTOM", 0, -out)
    end
    anchor:SetSize(long, long)
end

local function StyleArc(tex, arc)
    local c = arc.color
    if c then tex:SetVertexColor(c[1] / 255, c[2] / 255, c[3] / 255) else tex:SetVertexColor(1, 1, 1) end
    tex:SetAlpha(((ns.db and ns.db.procArcAlpha) or 0.8) * (arc.alpha or 1))
    if tex.pulse then
        if ns.db and ns.db.procGlow then tex.pulse:Play() else tex.pulse:Stop() end
    end
end

local function NewArcTexture(parent, arc, layer)
    local tex = parent:CreateTexture(nil, layer or "BACKGROUND")
    tex:SetTexture(ns.ARC_TEXTURES[arc.tex] or arc.tex)
    if tex.SetBlendMode then tex:SetBlendMode("ADD") end -- like Blizzard's: glows, no dark box
    -- Gentle breathing, like the game's arcs (only with "Pulsing glow" on)
    local g = tex:CreateAnimationGroup()
    local a = g:CreateAnimation("Scale")
    if a.SetScaleFrom then a:SetScaleFrom(1, 1); a:SetScaleTo(1.06, 1.06) end
    a:SetDuration(0.6)
    if a.SetSmoothing then a:SetSmoothing("IN_OUT") end
    g:SetLooping("BOUNCE")
    tex.pulse = g
    return tex
end

-- Called when a proc icon's bar is set up (Procs.lua): give it the proc's arc(s)
function ns.AttachArcs(bar, proc)
    if not bar or not proc.arc or rawget(bar, "fbpArcs") then return end
    local list = {}
    for _, posKey in ipairs(SplitPositions(proc.arc.pos)) do
        local tex = NewArcTexture(bar, proc.arc)
        tex.arcPos = posKey
        list[#list + 1] = tex
    end
    rawset(bar, "fbpArcs", list)
    rawset(bar, "fbpArc", proc.arc)
    owners[#owners + 1] = bar
    ns.ApplyArcsTo(bar)
end

function ns.ApplyArcsTo(bar)
    local list, arc = rawget(bar, "fbpArcs"), rawget(bar, "fbpArc")
    if not list then return end
    local on = ns.db and ns.db.procArcs ~= false
    for _, tex in ipairs(list) do
        PlaceArc(tex, arc, tex.arcPos)
        StyleArc(tex, arc)
        tex:SetShown(on)
    end
end

-- Greyed (Execute when short on rage): grey arcs too
function ns.SetArcsDesaturated(bar, grey)
    local list = bar and rawget(bar, "fbpArcs")
    if not list then return end
    for _, tex in ipairs(list) do tex:SetDesaturated(grey and true or false) end
end

-- While unlocked: the arc(s) of the first enabled proc that has one, so size and opacity can be judged
function ns.UpdateArcPreview()
    for _, t in ipairs(previews) do t:Hide() end
    if not ns.unlocked or not ns.db or not ns.db.procArcs or not ns.db.showProcs then return end
    local arc
    for _, proc in ipairs(ns.PROCS[ns.playerClass] or {}) do
        if proc.arc and ns.ProcActive(proc.key) then arc = proc.arc; break end
    end
    if not arc then return end
    for i, posKey in ipairs(SplitPositions(arc.pos)) do
        local t = previews[i]
        if not t then
            t = NewArcTexture(anchor, arc, "ARTWORK")
            previews[i] = t
        end
        t:SetTexture(ns.ARC_TEXTURES[arc.tex] or arc.tex)
        PlaceArc(t, arc, posKey)
        StyleArc(t, arc)
        t:Show()
    end
end

-- Options changed (on/off, size, opacity, pulse)
function ns.LayoutArcs()
    ns.RunOutOfCombat("arcs", function()
        for _, bar in ipairs(owners) do ns.ApplyArcsTo(bar) end
        ns.UpdateArcPreview()
    end)
end
