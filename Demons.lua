local ADDON, ns = ...

--[[
  Demon summon button (warlocks only).
  Left-click: summon the remembered demon.
  Right-click: open/close the list of demons. Clicking one summons it and makes
  it the new face of the button.
  Everything runs through Blizzard's secure snippets, so it works in combat.
]]

local main, flyout
local children = {}

local function IsDemonShown(key)
    local v = ns.db.demon.show[key]
    if v == nil then
        for _, d in ipairs(ns.DEMONS) do
            if d.key == key then return d.default end
        end
    end
    return v
end
ns.IsDemonShown = IsDemonShown

function ns.SetDemonShown(key, shown)
    ns.db.demon.show[key] = shown and true or false
    ns.RunOutOfCombat("demons", ns.LayoutDemons)
end

-- Learned demons, in data order: { { key, id, name, texture }, ... }
local function KnownDemons(onlyShown)
    local known = ns.known or ns.ScanSpellbook()
    local list = {}
    for _, d in ipairs(ns.DEMONS) do
        local name = ns.SpellName(d.spell)
        local k = name and known[name]
        if k and (not onlyShown or IsDemonShown(d.key)) then
            list[#list + 1] = { key = d.key, id = k.id, name = name, texture = ns.SpellTexture(k.id) }
        end
    end
    return list
end
ns.KnownDemons = KnownDemons

function ns.DemonButtonActive()
    return ns.playerClass == "WARLOCK" and ns.db and ns.db.demon.enabled and main ~= nil and main:IsShown()
end

local function ShowTooltip(self)
    if not ns.db.tooltips then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local spell = self:GetAttribute("spell")
    if spell then GameTooltip:SetSpellByID(spell) end
    if self == main then
        GameTooltip:AddLine("Left-click: summon   Right-click: choose demon", 0.3, 1, 0.3)
    end
    GameTooltip:Show()
end

local function StyleButton(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
    b:SetScript("OnEnter", ShowTooltip)
    b:SetScript("OnLeave", GameTooltip_Hide)
end

function ns.InitDemons()
    if ns.playerClass ~= "WARLOCK" then return end
    local header = ns.demonAnchor

    main = CreateFrame("Button", "ForeverBuffsAndProcsDemonButton", header, "SecureActionButtonTemplate")
    main:RegisterForClicks("AnyUp", "AnyDown")
    main:SetPoint("CENTER", header, "CENTER")
    main:SetAttribute("type", "spell")
    StyleButton(main)
    main.arrow = main:CreateTexture(nil, "OVERLAY")
    main.arrow:SetTexture("Interface\\Buttons\\Arrow-Up-Up")
    main.arrow:SetSize(14, 14)
    main:Hide()

    -- Protected container so secure snippets may show/hide it in combat
    flyout = CreateFrame("Frame", "ForeverBuffsAndProcsDemonFlyout", main, "SecureFrameTemplate")
    flyout:SetAllPoints(main)
    flyout:Hide()
    SecureHandlerSetFrameRef(main, "flyout", flyout)

    -- Right-click toggles the list (on the down-stroke only) and never casts
    header:WrapScript(main, "OnClick", [=[
        if button == "RightButton" then
            if down then
                local f = self:GetFrameRef("flyout")
                if f:IsShown() then f:Hide() else f:Show() end
            end
            return false
        end
    ]=])

    for i, _ in ipairs(ns.DEMONS) do
        local b = CreateFrame("Button", "ForeverBuffsAndProcsDemonChoice" .. i, flyout, "SecureActionButtonTemplate")
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:SetAttribute("type", "spell")
        StyleButton(b)
        SecureHandlerSetFrameRef(b, "main", main)
        SecureHandlerSetFrameRef(b, "flyout", flyout)
        -- Picking a demon makes it the face of the main button...
        header:WrapScript(b, "OnClick", [=[
            if down then
                self:GetFrameRef("main"):SetAttribute("spell", self:GetAttribute("spell"))
            end
        ]=])
        -- ...and closes the list after the click has been handled
        header:WrapScript(b, "PostClick", [=[
            if not down then self:GetFrameRef("flyout"):Hide() end
        ]=])
        -- Insecure part: update the icon and remember the choice (allowed in combat)
        b:HookScript("OnClick", function(self, button, down)
            if not down or not self.demonKey then return end
            ns.db.demon.last = self.demonKey
            main.icon:SetTexture(self.icon:GetTexture())
        end)
        b:Hide()
        children[i] = b
    end
    ns.demonButtons = { main }
    for _, b in ipairs(children) do ns.demonButtons[#ns.demonButtons + 1] = b end
end

local DIRS = {
    up = { 0, 1, "Interface\\Buttons\\Arrow-Up-Up", "TOP" },
    down = { 0, -1, "Interface\\Buttons\\Arrow-Down-Up", "BOTTOM" },
    left = { -1, 0, "Interface\\Buttons\\Arrow-Up-Up", "LEFT" },
    right = { 1, 0, "Interface\\Buttons\\Arrow-Up-Up", "RIGHT" },
}

function ns.NormalizeDemonDirection()
    local d = ns.db.demon
    if d.orientation == "horizontal" and d.direction ~= "left" and d.direction ~= "right" then d.direction = "right" end
    if d.orientation ~= "horizontal" and d.direction ~= "up" and d.direction ~= "down" then d.direction = "up" end
end

function ns.LayoutDemons()
    if not main or InCombatLockdown() then return end
    local cfg = ns.db.demon
    ns.NormalizeDemonDirection()
    local list = KnownDemons(true)

    if not cfg.enabled or #list == 0 then
        main:Hide()
        flyout:Hide()
        ns.demonAnchor:SetSize(1, 1)
        return
    end

    local size, gap = cfg.size, ns.db.spacing
    ns.demonAnchor:SetSize(size, size)
    main:SetSize(size, size)

    -- Face of the button: the remembered demon if still available, else the first one
    local face = list[1]
    for _, d in ipairs(list) do
        if d.key == cfg.last then face = d end
    end
    main:SetAttribute("spell", face.id)
    main.icon:SetTexture(face.texture)

    local dir = DIRS[cfg.direction] or DIRS.up
    main.arrow:ClearAllPoints()
    main.arrow:SetPoint("CENTER", main, dir[4], 0, 0)
    main.arrow:SetTexture(dir[3])
    if cfg.direction == "left" then
        main.arrow:SetRotation(math.pi / 2)
    elseif cfg.direction == "right" then
        main.arrow:SetRotation(-math.pi / 2)
    else
        main.arrow:SetRotation(0)
    end

    for i, b in ipairs(children) do
        local d = list[i]
        if d then
            b.demonKey = d.key
            b:SetAttribute("spell", d.id)
            b.icon:SetTexture(d.texture)
            b:SetSize(size, size)
            b:ClearAllPoints()
            b:SetPoint("CENTER", main, "CENTER", dir[1] * i * (size + gap), dir[2] * i * (size + gap))
            b:Show()
        else
            b.demonKey = nil
            b:Hide()
        end
    end
    main:Show()
end
