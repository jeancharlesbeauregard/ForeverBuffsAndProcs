local ADDON, ns = ...

--[[
  Menu skins: the look of the options window, the Positions window and the consumable picker.
  (The look of the icons on screen is the separate "Style" setting, Skin.lua.)

  ADDING A SKIN: add a row to ns.MENU_SKINS below. Colors are { r, g, b, a } from 0 to 1.
    key       saved in settings
    label     shown in the Menu skin dropdown
    flat      true = flat panels and 1-pixel borders drawn with the colors below
    useElvUI  true = when ElvUI is loaded, use ElvUI's own skinning (exact match); else the flat look
    detect    optional: an addon name; Automatic picks this skin when that addon is loaded
    window    window background      panel   insets, boxes, edit boxes
    border    1-pixel borders         button  button background
    hover     border color on mouse-over, and the selected tab
    check     the slider thumb (and the checkbox square, if `tick` is not given)
    tick      optional: the colour of the filled square in a ticked checkbox
  Every flat skin shows a ticked checkbox as a filled square (gold for ElvUI dark, like ElvUI's own
  checkboxes); the Blizzard skin keeps the Blizzard check mark. One pattern for every checkbox.
  The Blizzard skin changes nothing. A skin is applied when a window is built, so changing it
  needs a /reload (the option offers one).
]]
ns.MENU_SKINS = {
    { key = "blizzard", label = "Blizzard" },
    { key = "elvui", label = "ElvUI dark", flat = true, useElvUI = true, detect = "ElvUI",
      window = { 0.06, 0.06, 0.06, 0.92 }, panel = { 0.1, 0.1, 0.1, 0.85 }, border = { 0, 0, 0, 1 },
      button = { 0.12, 0.12, 0.12, 1 }, hover = { 0.09, 0.52, 0.82, 1 }, check = { 0.09, 0.52, 0.82, 1 },
      tick = { 1, 0.82, 0, 0.8 } }, -- ElvUI's gold checkbox square
}

local WHITE = "Interface\\Buttons\\WHITE8x8"

-- The skin in use: the chosen one, or for Automatic the first skin whose addon is loaded
function ns.MenuSkin()
    local want = ns.db and ns.db.menuSkin or "auto"
    if want ~= "auto" then
        for _, s in ipairs(ns.MENU_SKINS) do if s.key == want then return s end end
    end
    for _, s in ipairs(ns.MENU_SKINS) do
        if s.detect and C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(s.detect) then return s end
    end
    return ns.MENU_SKINS[1]
end

---------------------------------------------------------------------------
-- Flat look
---------------------------------------------------------------------------
local function Own(tex) rawset(tex, "fbpOwn", true); return tex end

local function SetColor(tex, c) tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1) end

-- Background plus four 1-pixel edges, inset by `inset` pixels (for checkboxes)
local function Flat(f, bg, border, inset)
    inset = inset or 0
    if not rawget(f, "fbpFlat") then
        local t = { bg = Own(f:CreateTexture(nil, "BACKGROUND", nil, -7)) }
        for _, side in ipairs({ "top", "bottom", "left", "right" }) do t[side] = Own(f:CreateTexture(nil, "BORDER", nil, 7)) end
        rawset(f, "fbpFlat", t)
    end
    local t = rawget(f, "fbpFlat")
    t.bg:ClearAllPoints()
    t.bg:SetPoint("TOPLEFT", inset, -inset)
    t.bg:SetPoint("BOTTOMRIGHT", -inset, inset)
    SetColor(t.bg, bg)
    t.top:ClearAllPoints(); t.top:SetPoint("TOPLEFT", inset, -inset); t.top:SetPoint("TOPRIGHT", -inset, -inset); t.top:SetHeight(1)
    t.bottom:ClearAllPoints(); t.bottom:SetPoint("BOTTOMLEFT", inset, inset); t.bottom:SetPoint("BOTTOMRIGHT", -inset, inset); t.bottom:SetHeight(1)
    t.left:ClearAllPoints(); t.left:SetPoint("TOPLEFT", inset, -inset); t.left:SetPoint("BOTTOMLEFT", inset, inset); t.left:SetWidth(1)
    t.right:ClearAllPoints(); t.right:SetPoint("TOPRIGHT", -inset, -inset); t.right:SetPoint("BOTTOMRIGHT", -inset, inset); t.right:SetWidth(1)
    for _, side in ipairs({ "top", "bottom", "left", "right" }) do SetColor(t[side], border) end
    return t
end

local function Border(f, c)
    local t = rawget(f, "fbpFlat")
    if t then for _, side in ipairs({ "top", "bottom", "left", "right" }) do SetColor(t[side], c) end end
end

-- Hide a frame's own Blizzard textures (not ours, not text)
local function HideTextures(f)
    for _, r in ipairs({ f:GetRegions() }) do
        if r.GetObjectType and r:GetObjectType() == "Texture" and not rawget(r, "fbpOwn") then r:SetAlpha(0) end
    end
end

local function HideKeys(f, keys)
    for _, k in ipairs(keys) do
        local t = rawget(f, k)
        if type(t) == "table" and t.SetAlpha then t:SetAlpha(0) end
    end
end

local function HoverBorder(f, skin)
    if rawget(f, "fbpHover") then return end
    rawset(f, "fbpHover", true)
    f:HookScript("OnEnter", function(self) Border(self, skin.hover) end)
    f:HookScript("OnLeave", function(self) Border(self, skin.border) end)
end

local FlatSkin = {}
function FlatSkin.window(f, skin)
    HideTextures(f)
    local inset = rawget(f, "Inset")
    if type(inset) == "table" and inset.GetRegions then HideTextures(inset) end
    if f.SetBackdrop and rawget(f, "backdropInfo") ~= nil then -- BackdropTemplate windows (Positions)
        f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        f:SetBackdropColor(unpack(skin.window))
        f:SetBackdropBorderColor(unpack(skin.border))
    else
        Flat(f, skin.window, skin.border)
    end
    local close = rawget(f, "CloseButton")
    if type(close) == "table" and close.GetNormalTexture then
        for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
            local t = close[get] and close[get](close)
            if t and t.SetAlpha then t:SetAlpha(0) end
        end
        Flat(close, skin.button, skin.border, 4)
        if not rawget(close, "fbpX") then
            local x = close:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            x:SetPoint("CENTER", 0, 1)
            x:SetText("x")
            rawset(close, "fbpX", x)
        end
        HoverBorder(close, skin)
    end
end

function FlatSkin.button(b, skin)
    HideKeys(b, { "Left", "Middle", "Right", "LeftSeparator", "RightSeparator" })
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture" }) do
        local t = b[get] and b[get](b)
        if t and t.SetAlpha and not rawget(t, "fbpOwn") then t:SetAlpha(0) end
    end
    Flat(b, skin.button, skin.border)
    b:SetHighlightTexture(WHITE)
    local hl = b:GetHighlightTexture()
    if hl then hl:SetVertexColor(skin.hover[1], skin.hover[2], skin.hover[3], 0.2); Own(hl) end
    HoverBorder(b, skin)
end

-- A ticked checkbox shows a filled square in the skin's tick colour (ElvUI: gold), also when disabled (grey).
-- Changes the existing checked texture in place, so it works on top of ElvUI's HandleCheckBox too
-- (which may block SetCheckedTexture, or leave the Blizzard check mark when its checkbox skin is off).
local function TickSquare(c, skin)
    local ck = c.GetCheckedTexture and c:GetCheckedTexture()
    if not ck then c:SetCheckedTexture(WHITE); ck = c:GetCheckedTexture() end
    if not ck then return end
    local box = rawget(c, "backdrop")
    ck:SetTexture(WHITE)
    ck:SetTexCoord(0, 1, 0, 1)
    ck:ClearAllPoints()
    if type(box) == "table" and box.GetObjectType then
        ck:SetPoint("TOPLEFT", box, "TOPLEFT", 2, -2); ck:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -2, 2)
    else
        ck:SetPoint("TOPLEFT", 7, -7); ck:SetPoint("BOTTOMRIGHT", -7, 7)
    end
    local t = skin.tick or skin.check
    ck:SetVertexColor(t[1], t[2], t[3], t[4] or 1)
    ck:SetAlpha(1)
    Own(ck)
    local dis = c.GetDisabledCheckedTexture and c:GetDisabledCheckedTexture()
    if dis then
        dis:SetTexture(WHITE); dis:SetTexCoord(0, 1, 0, 1)
        dis:ClearAllPoints(); dis:SetAllPoints(ck)
        dis:SetVertexColor(0.5, 0.5, 0.5, 0.8)
        Own(dis)
    end
    rawset(c, "fbpTick", true)
end
ns.MenuTickSquare = TickSquare

function FlatSkin.check(c, skin)
    c:SetNormalTexture(WHITE)
    local n = c:GetNormalTexture(); if n then n:SetAlpha(0) end
    c:SetPushedTexture(WHITE)
    local p = c:GetPushedTexture(); if p then p:SetAlpha(0) end
    c:SetHighlightTexture(WHITE)
    local hl = c:GetHighlightTexture()
    if hl then
        hl:ClearAllPoints(); hl:SetPoint("TOPLEFT", 5, -5); hl:SetPoint("BOTTOMRIGHT", -5, 5)
        hl:SetVertexColor(skin.hover[1], skin.hover[2], skin.hover[3], 0.3)
    end
    c:SetCheckedTexture(WHITE)
    TickSquare(c, skin)
    Flat(c, skin.panel, skin.border, 4)
end

function FlatSkin.slider(s, skin)
    if s.SetBackdrop then
        s:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
        s:SetBackdropColor(unpack(skin.panel))
        s:SetBackdropBorderColor(unpack(skin.border))
    end
    s:SetThumbTexture(WHITE)
    local th = s:GetThumbTexture()
    if th then th:SetSize(8, 16); th:SetVertexColor(unpack(skin.check)) end
end

function FlatSkin.edit(e, skin)
    HideKeys(e, { "Left", "Middle", "Right" })
    Flat(e, skin.panel, skin.border, 0)
    HoverBorder(e, skin)
end

function FlatSkin.dropdown(d, skin)
    HideKeys(d, { "Background", "Left", "Middle", "Right" })
    Flat(d, skin.button, skin.border)
    HoverBorder(d, skin)
end

---------------------------------------------------------------------------
-- ElvUI's own skinning, when it's loaded
---------------------------------------------------------------------------
local function ElvSkins()
    local E = ElvUI and ElvUI[1]
    local ok, S = pcall(function() return E and E.GetModule and E:GetModule("Skins", true) end)
    return ok and S or nil
end

local ELV = {
    window = function(S, f) S:HandleFrame(f, true) if rawget(f, "CloseButton") then S:HandleCloseButton(f.CloseButton) end end,
    button = function(S, b) S:HandleButton(b) end,
    check = function(S, c, skin) S:HandleCheckBox(c); TickSquare(c, skin) end, -- always the gold square
    slider = function(S, s) S:HandleSliderFrame(s) end,
    edit = function(S, e) S:HandleEditBox(e) end,
    dropdown = function(S, d) S:HandleDropDownBox(d) end,
}

---------------------------------------------------------------------------
-- Walking a window
---------------------------------------------------------------------------
-- What kind of widget this is, by its type and the parts its Blizzard template gives it
local function KindOf(f)
    local tagged = rawget(f, "fbpSkinKind")
    if tagged then return tagged end
    local t = f.GetObjectType and f:GetObjectType()
    if t == "CheckButton" then return "check" end
    if t == "Slider" then return "slider" end
    if t == "EditBox" then return "edit" end
    if t == "DropdownButton" then return "dropdown" end
    if t == "Button" and type(rawget(f, "Left")) == "table" and type(rawget(f, "Right")) == "table" then return "button" end
end

local function SkinOne(f, kind, skin, S)
    if rawget(f, "fbpSkinned") then return end
    rawset(f, "fbpSkinned", skin.key)
    if S and skin.useElvUI and ELV[kind] then
        local ok = pcall(ELV[kind], S, f, skin)
        if ok then return end
    end
    if skin.flat and FlatSkin[kind] then pcall(FlatSkin[kind], f, skin) end
end

---------------------------------------------------------------------------
-- ElvUI's font (1.2.x): with the ElvUI dark skin, every text in our windows uses the font chosen
-- in ElvUI (E.media.normFont). Sizes, colours and outlines stay as they were: each Blizzard font
-- object (GameFontNormal, GameFontHighlightSmall...) gets a copy with only the face changed.
---------------------------------------------------------------------------
local fontCopies, copyCount = {}, 0

function ns.ElvUIFont()
    local ok, E = pcall(function() return ElvUI and ElvUI[1] end)
    if ok and type(E) == "table" and type(E.media) == "table" and type(E.media.normFont) == "string" then
        return E.media.normFont
    end
end

local function FontCopy(obj, face)
    if type(obj) == "string" then obj = _G[obj] end
    if type(obj) ~= "table" or not obj.GetFont or not CreateFont then return nil end
    local key = (obj.GetName and obj:GetName()) or tostring(obj)
    key = key .. "|" .. face
    if fontCopies[key] then return fontCopies[key] end
    local _, size, flags = obj:GetFont()
    copyCount = copyCount + 1
    local c = CreateFont("ForeverBuffsAndProcsFont" .. copyCount)
    if c.CopyFontObject then c:CopyFontObject(obj) end
    c:SetFont(face, size or 12, flags or "")
    fontCopies[key] = c
    return c
end

local function UseFace(fs, face)
    if rawget(fs, "fbpFace") == face then return end
    local copy = fs.GetFontObject and FontCopy(fs:GetFontObject(), face)
    if copy then
        fs:SetFontObject(copy)
    elseif fs.GetFont then -- no font object (a font set by hand): keep its size and outline
        local _, size, flags = fs:GetFont()
        if size then fs:SetFont(face, size, flags or "") end
    end
    rawset(fs, "fbpFace", face)
end

-- Every text in a frame and its children: font strings, button labels (normal, hover, disabled), edit boxes
local function ApplyFace(f, face)
    for _, r in ipairs({ f:GetRegions() }) do
        if r.GetObjectType and r:GetObjectType() == "FontString" then UseFace(r, face) end
    end
    local kind = f.GetObjectType and f:GetObjectType()
    if (kind == "Button" or kind == "CheckButton") and f.GetNormalFontObject and not rawget(f, "fbpFace") then
        for _, which in ipairs({ "Normal", "Highlight", "Disabled" }) do
            local copy = FontCopy(f["Get" .. which .. "FontObject"](f), face)
            if copy then f["Set" .. which .. "FontObject"](f, copy) end
        end
        local fs = f.GetFontString and f:GetFontString()
        if fs then rawset(fs, "fbpFace", face) end
        rawset(f, "fbpFace", face)
    elseif kind == "EditBox" and not rawget(f, "fbpFace") then
        UseFace(f, face)
    end
    for _, child in ipairs({ f:GetChildren() }) do ApplyFace(child, face) end
end

-- For our own windows that don't take a menu skin (preview frames, the flight-master list)
function ns.ApplyMenuFont(f)
    if not f then return end
    local skin = ns.MenuSkin()
    local face = skin.useElvUI and ns.ElvUIFont()
    if face then ApplyFace(f, face) end
end

local function Walk(f, skin, S)
    for _, child in ipairs({ f:GetChildren() }) do
        local kind = KindOf(child)
        if kind then SkinOne(child, kind, skin, S) end
        Walk(child, skin, S)
    end
end

local function SkinText(root, skin)
    local face = skin.useElvUI and ns.ElvUIFont()
    if face then ApplyFace(root, face) end
end

-- Skins a whole window: the frame itself, then every button, checkbox, slider, edit box and dropdown in it
function ns.SkinMenu(root)
    if not root then return end
    local skin = ns.MenuSkin()
    rawset(root, "fbpMenuSkin", skin.key)
    if not skin.flat then return end
    local S = skin.useElvUI and ElvSkins() or nil
    SkinOne(root, "window", skin, S)
    Walk(root, skin, S)
    SkinText(root, skin)
end

-- Skins widgets added to a window after it was built (rows made when a sub-tab opens), with the
-- skin the window was built with, so a checkbox looks the same whichever tab created it.
function ns.SkinNewWidgets(root)
    local key = root and rawget(root, "fbpMenuSkin")
    if not key then return end
    local skin
    for _, s in ipairs(ns.MENU_SKINS) do if s.key == key then skin = s end end
    if not skin or not skin.flat then return end
    Walk(root, skin, skin.useElvUI and ElvSkins() or nil)
    SkinText(root, skin)
end

-- Panels inside a window (inset boxes), flat skins only
function ns.SkinPanel(f)
    local skin = ns.MenuSkin()
    if skin.flat and f then Flat(f, skin.panel, skin.border) end
end
