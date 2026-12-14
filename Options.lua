local ADDON, ns = ...

local frame
local pages, tabButtons = {}, {}
local refreshers = {}
local selectedClass = {}  -- page name -> class shown in the class sub-tabs
-- Search: every labelled option registers here as it's built ({ widget, text }); see the Search section
local searchables = {}
local function Searchable(widget, text, parent)
    if type(text) == "string" and text ~= "" then
        searchables[#searchables + 1] = { widget = widget, text = text, parent = parent }
    end
end

---------------------------------------------------------------------------
-- Small widget builders (kept simple so they work on any client version)
---------------------------------------------------------------------------
local function Text(parent, template, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
    fs:SetText(text or "")
    if template == "GameFontNormalLarge" then Searchable(fs, text, parent) end -- section titles
    return fs
end

local function MakeButton(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 120, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    Searchable(b, text, parent)
    return b
end

local function MakeCheck(parent, label, get, set)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetSize(24, 24)
    Searchable(c, label, parent)
    c.labelText = Text(c, "GameFontHighlight", label)
    c.labelText:SetPoint("LEFT", c, "RIGHT", 4, 0)
    c:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    c.Refresh = function() c:SetChecked(get() and true or false) end
    refreshers[#refreshers + 1] = c.Refresh
    return c
end

-- 1.7.0: no explanatory grey text in the menus. Where a note used to be, an empty hidden
-- anchor stays, so what was placed under it moves up and nothing else changes.
local function NoNote(parent)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    fs:SetText("")
    fs:SetHeight(1)
    fs:SetWidth(1)
    fs:Hide()
    return fs
end

-- A row's description, shown on hover instead of as grey text (widget.fbpTip may change later)
local function HoverTip(widget, text)
    widget.fbpTip = text
    if rawget(widget, "fbpTipHooked") then return end
    widget.fbpTipHooked = true
    widget:HookScript("OnEnter", function(self)
        local t = rawget(self, "fbpTip")
        if type(t) ~= "string" or t == "" then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(t, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function MakeSlider(parent, label, minV, maxV, step, get, set)
    local s = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    s:SetOrientation("HORIZONTAL")
    s:SetSize(220, 16)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    s:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true, tileSize = 8, edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s.label = Text(s, "GameFontHighlight", label) -- control labels are white; titles are yellow
    Searchable(s, label, parent)
    s.label:SetPoint("BOTTOMLEFT", s, "TOPLEFT", 0, 3)
    s.value = Text(s, "GameFontHighlightSmall")
    s.value:SetPoint("LEFT", s, "RIGHT", 8, 0)
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, delta)
        self:SetValue(self:GetValue() + delta * step)
    end)
    s:SetScript("OnValueChanged", function(self, v)
        v = math.floor(v / step + 0.5) * step
        self.value:SetText(v)
        if not self.updating then set(v) end
    end)
    s.Refresh = function()
        s.updating = true
        s:SetValue(get())
        s.value:SetText(get())
        s.updating = false
    end
    refreshers[#refreshers + 1] = s.Refresh
    return s
end

local function ClassLabel(class)
    if class == "GENERAL" then return "General" end
    if class == "RACIALS" then return "Racials" end
    if class == "PROFESSIONS" then return "Professions" end
    if class == "ITEMS" then return "Items" end
    local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class])
        or (class:sub(1, 1) .. class:sub(2):lower()) -- "WARRIOR" -> "Warrior"
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return color and color:WrapTextInColorCode(name) or name
end

---------------------------------------------------------------------------
-- General page
---------------------------------------------------------------------------
local function BuildGeneral(page)
    local function changed() ns.ApplyLayout() end

    local h1 = Text(page, "GameFontNormalLarge", "Size")
    h1:SetPoint("TOPLEFT", 16, -12)
    local s1 = MakeSlider(page, "Buff icon size", 20, 80, 1, function() return ns.db.buffSize end,
        function(v) ns.db.buffSize = v; changed() end)
    s1:SetPoint("TOPLEFT", h1, "BOTTOMLEFT", 0, -26)
    local s2 = MakeSlider(page, "Proc icon size", 20, 120, 1, function() return ns.db.procSize end,
        function(v) ns.db.procSize = v; changed() end)
    s2:SetPoint("TOPLEFT", s1, "BOTTOMLEFT", 0, -34)
    local s3 = MakeSlider(page, "Space between icons", 0, 20, 1, function() return ns.db.spacing end,
        function(v) ns.db.spacing = v; changed() end)
    s3:SetPoint("TOPLEFT", s2, "BOTTOMLEFT", 0, -34)

    -- Right column: the minimap button on top; Positions and Profile pinned to the bottom right
    -- (built from the bottom up, so whatever is added above never moves them)
    local RX = 380
    local hm = Text(page, "GameFontNormalLarge", "Minimap button")
    hm:SetPoint("TOPLEFT", page, "TOPLEFT", RX, -12)
    local mm1 = MakeCheck(page, "Show the minimap button", function() return ns.db.utilities.minimap end,
        function(v) ns.db.utilities.minimap = v; ns.UpdateTradeCooldowns() end)
    mm1:SetPoint("TOPLEFT", hm, "BOTTOMLEFT", -4, -6)
    local mm2 = MakeCheck(page, "Classic gold ring (in every style)", function() return ns.db.utilities.minimapRing end,
        function(v) ns.db.utilities.minimapRing = v; ns.ApplyStyle() end)
    mm2:SetPoint("TOPLEFT", mm1, "BOTTOMLEFT", 0, -2)
    ns.minimapShowCheck, ns.minimapRingCheck = mm1, mm2
    local hu = Text(page, "GameFontNormalLarge", "Updates")
    hu:SetPoint("TOPLEFT", mm2, "BOTTOMLEFT", 4, -16)
    local vc = MakeCheck(page, "Tell me when a newer version is out", function() return ns.db.utilities.versionCheck end,
        function(v) ns.db.utilities.versionCheck = v; if v then ns.AnnounceVersion() end end)
    vc:SetPoint("TOPLEFT", hu, "BOTTOMLEFT", -4, -6)
    HoverTip(vc, "Addons can't go online: other players' copies in your guild and group share their version, and you're told once when one is newer.")
    ns.versionCheckBox = vc

    local h2 = Text(page, "GameFontNormalLarge", "Positions")
    local reset = MakeButton(page, "Reset positions", 140, function() ns.ResetPositions() end)
    local hp = Text(page, "GameFontNormalLarge", "Profile")
    local current = Text(page, "GameFontHighlight")
    ns.positionsTitle, ns.resetPositionsButton, ns.profileTitle = h2, reset, hp

    -- Switch: Blizzard dropdown if available, otherwise a button that cycles through profiles
    local okDD, dd = pcall(CreateFrame, "DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    local switcher
    if okDD and dd and dd.SetupMenu then
        dd:SetWidth(170)
        dd:SetupMenu(function(_, rootMenu)
            for _, name in ipairs(ns.ProfileNames()) do
                rootMenu:CreateRadio(name, function() return ns.profileName == name end,
                    function() ns.SetProfile(name) end)
            end
        end)
        switcher = dd
    else
        switcher = MakeButton(page, "Next profile", 170, function()
            local names = ns.ProfileNames()
            for i, n in ipairs(names) do
                if n == ns.profileName then ns.SetProfile(names[i % #names + 1]) return end
            end
        end)
    end

    local nameBox = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
    nameBox:SetSize(150, 22)
    nameBox:SetAutoFocus(false)
    nameBox:SetMaxLetters(32)
    local create = MakeButton(page, "New (copy of current)", 160, function()
        ns.SetProfile(nameBox:GetText())
        nameBox:SetText("")
        nameBox:ClearFocus()
    end)
    create:SetPoint("LEFT", nameBox, "RIGHT", 8, 0)
    nameBox:SetScript("OnEnterPressed", function() create:Click() end)
    nameBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local del = MakeButton(page, "Delete profile", 120, function() ns.DeleteProfile(ns.profileName) end)
    local resetP = MakeButton(page, "Reset profile", 120, function() ns.ResetProfile() end)
    resetP:SetPoint("LEFT", del, "RIGHT", 8, 0)
    -- Bottom up: Delete/Reset profile, name box, switcher, "This character uses", Profile, Reset positions, Positions
    del:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", RX, 24)
    nameBox:SetPoint("BOTTOMLEFT", del, "TOPLEFT", 6, 10)
    switcher:SetPoint("BOTTOMLEFT", nameBox, "TOPLEFT", -6, 10)
    current:SetPoint("BOTTOMLEFT", switcher, "TOPLEFT", 0, 8)
    hp:SetPoint("BOTTOMLEFT", current, "TOPLEFT", 0, 6)
    reset:SetPoint("BOTTOMLEFT", hp, "TOPLEFT", 0, 22)
    h2:SetPoint("BOTTOMLEFT", reset, "TOPLEFT", 0, 8)

    refreshers[#refreshers + 1] = function()
        current:SetText("This character uses: |cffffd100" .. tostring(ns.profileName) .. "|r")
        del:SetEnabled(ns.profileName ~= "Default")
        if switcher.GenerateMenu then switcher:GenerateMenu() end
    end

    local s4 = MakeSlider(page, "Spell arc size (%)", 50, 200, 5, function() return math.floor((ns.db.procArcScale or 1) * 100 + 0.5) end,
        function(v) ns.db.procArcScale = v / 100; ns.LayoutArcs() end)
    s4:SetPoint("TOPLEFT", s3, "BOTTOMLEFT", 0, -34)
    local s5 = MakeSlider(page, "Spell arc opacity (%)", 20, 100, 5, function() return math.floor((ns.db.procArcAlpha or 0.8) * 100 + 0.5) end,
        function(v) ns.db.procArcAlpha = v / 100; ns.LayoutArcs() end)
    s5:SetPoint("TOPLEFT", s4, "BOTTOMLEFT", 0, -34)

    local sizeNote = NoNote(page)
    sizeNote:SetPoint("TOPLEFT", s5, "BOTTOMLEFT", 0, -10)
    sizeNote:SetWidth(330) -- wrap before the right column
    sizeNote:SetJustifyH("LEFT")
    local h3 = Text(page, "GameFontNormalLarge", "Behavior")
    h3:SetPoint("TOPLEFT", sizeNote, "BOTTOMLEFT", 0, -16)
    h3:SetText("Appearance and behavior")
    local c1 = MakeCheck(page, "Show tooltips on buff icons", function() return ns.db.tooltips end,
        function(v) ns.db.tooltips = v end)
    c1:SetPoint("TOPLEFT", h3, "BOTTOMLEFT", -4, -6)
    local c2 = MakeCheck(page, "Hide buff icons while mounted", function() return ns.db.hideMounted end,
        function(v) ns.db.hideMounted = v; ns.UpdateVisibilityDriver() end)
    c2:SetPoint("TOPLEFT", c1, "BOTTOMLEFT", 0, -2)

    -- Style: a dropdown (or, if Blizzard's dropdown isn't available, a button that cycles)
    local STYLES = {
        { key = "auto", label = "Automatic" },
        { key = "blizzard", label = "Blizzard" },
        { key = "minimal", label = "Minimal (ElvUI-like)" },
    }
    local function StyleLabel()
        for _, st in ipairs(STYLES) do
            if st.key == (ns.db.style or "auto") then return st.label end
        end
        return STYLES[1].label
    end
    local function SetStyle(key)
        ns.db.style = key
        ns.ApplyStyle()
        ns.ApplyLayout()
        ns.RefreshOptions()
    end
    local styleLabel = Text(page, "GameFontHighlight", "Style:")
    styleLabel:SetPoint("TOPLEFT", c2, "BOTTOMLEFT", 4, -14)
    local okSD, styleDD = pcall(CreateFrame, "DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    if okSD and styleDD and styleDD.SetupMenu then
        styleDD:SetWidth(180)
        styleDD:SetupMenu(function(_, rootMenu)
            for _, st in ipairs(STYLES) do
                rootMenu:CreateRadio(st.label,
                    function() return (ns.db.style or "auto") == st.key end,
                    function() SetStyle(st.key) end)
            end
        end)
        refreshers[#refreshers + 1] = function() if styleDD.GenerateMenu then styleDD:GenerateMenu() end end
    else
        styleDD = MakeButton(page, "", 180, function()
            local current = ns.db.style or "auto"
            for i, st in ipairs(STYLES) do
                if st.key == current then SetStyle(STYLES[i % #STYLES + 1].key) return end
            end
        end)
        refreshers[#refreshers + 1] = function() styleDD:SetText(StyleLabel()) end
    end
    styleDD:SetPoint("LEFT", styleLabel, "RIGHT", 10, 0)
    local styleNote = NoNote(page)
    styleNote:SetPoint("TOPLEFT", styleLabel, "BOTTOMLEFT", 0, -14)
    styleNote:SetWidth(270)
    styleNote:SetJustifyH("LEFT")
    -- Menu skin: the look of this window, the Positions window and the item picker
    local skinLabel = Text(page, "GameFontHighlight", "Menu skin:")
    skinLabel:SetPoint("TOPLEFT", styleNote, "BOTTOMLEFT", 0, -16)
    local function SkinLabel()
        if (ns.db.menuSkin or "auto") == "auto" then return "Automatic (" .. ns.MenuSkin().label .. ")" end
        return ns.MenuSkin().label
    end
    local reloadNote = Text(page, "GameFontDisableSmall", "")
    local reloadBtn = MakeButton(page, "Reload now", 90, function() ReloadUI() end)
    reloadBtn:Hide() -- shown only when a new skin waits for a reload
    local function SetMenuSkin(key)
        ns.db.menuSkin = key
        ns.RefreshOptions()
    end
    local skinChoices = { { key = "auto", label = "Automatic" } }
    for _, s in ipairs(ns.MENU_SKINS) do skinChoices[#skinChoices + 1] = { key = s.key, label = s.label } end
    local okMD, skinDD = pcall(CreateFrame, "DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    if okMD and skinDD and skinDD.SetupMenu then
        skinDD:SetWidth(180)
        skinDD:SetupMenu(function(_, rootMenu)
            for _, sk in ipairs(skinChoices) do
                rootMenu:CreateRadio(sk.label, function() return (ns.db.menuSkin or "auto") == sk.key end,
                    function() SetMenuSkin(sk.key) end)
            end
        end)
        refreshers[#refreshers + 1] = function() if skinDD.GenerateMenu then skinDD:GenerateMenu() end end
    else
        skinDD = MakeButton(page, "", 180, function()
            local current = ns.db.menuSkin or "auto"
            for i, sk in ipairs(skinChoices) do
                if sk.key == current then SetMenuSkin(skinChoices[i % #skinChoices + 1].key) return end
            end
        end)
        refreshers[#refreshers + 1] = function() skinDD:SetText(SkinLabel()) end
    end
    skinDD:SetPoint("LEFT", skinLabel, "RIGHT", 10, 0)
    ns.menuSkinDropdown = skinDD
    reloadNote:SetPoint("TOPLEFT", skinLabel, "BOTTOMLEFT", 0, -14)
    reloadNote:SetWidth(180)
    reloadNote:SetJustifyH("LEFT")
    reloadBtn:SetPoint("LEFT", reloadNote, "RIGHT", 6, 0)
    ns.menuSkinReload = reloadBtn
    refreshers[#refreshers + 1] = function()
        local applied = rawget(frame, "fbpMenuSkin")
        local pending = applied and applied ~= ns.MenuSkin().key
        reloadNote:SetText(pending and "|cffffd100Reload to apply the new skin.|r" or "")
        reloadBtn:SetShown(pending and true or false)
    end

    refreshers[#refreshers + 1] = function()
        styleNote:SetText("Minimal: ElvUI-like square icons with thin edges" ..
            (ns.ElvUILoaded() and ", using ElvUI's texture and font. ElvUI detected." or ". ElvUI not detected.") ..
            " Automatic uses it when ElvUI is installed.")
    end


    local note = NoNote(page)
    note:SetJustifyH("LEFT")
    note:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 16, 12)
end

---------------------------------------------------------------------------
-- Class list pages (Buffs and Procs)
---------------------------------------------------------------------------
local function BuffRowInfo(entry)
    local icon, name
    if entry.kind == "poison" then
        local p = ns.POISONS[entry.poison]
        icon = C_Item.GetItemIconByID(p.items[1])
        local hand = entry.hand == "off" and "Off hand" or "Main hand"
        name = hand .. ": " .. (C_Item.GetItemNameByID(p.items[1]) or p.label):gsub("%s+[IVX]+$", "")
    else
        icon = ns.SpellTexture(entry.spell)
        name = ns.SpellName(entry.spell) or entry.label
        for _, alt in ipairs(entry.alts or {}) do
            local altName = ns.SpellName(alt)
            if altName then name = name .. " / " .. altName end
        end
    end
    local note = ""
    return icon, name, note
end

local function ProcRowInfo(proc)
    local procName = ns.SpellName(proc.auras[1] or proc.usable)
    local castName = proc.cast and ns.SpellName(proc.cast) or proc.castName
    local name
    if procName and castName then
        name = procName .. "  |cff888888->|r  " .. castName
    else
        name = procName or proc.label
    end
    local note = ""
    return ns.ProcTexture(proc), name, note
end

-- The data list behind a class page
local function ClassTable(pageKey)
    if pageKey == "buffs" then return ns.BUFFS end
    if pageKey == "cooldowns" then return ns.COOLDOWNS end
    return ns.PROCS
end

local function BuildClassPage(page, pageKey)
    local raceHeads
    selectedClass[pageKey] = ns.playerClass
    local classButtons, rows = {}, {}
    page.fbpRows = rows

    local list = CreateFrame("Frame", nil, page)
    -- Buffs and Cooldowns: two rows of sub-tabs (General, Racials[, Professions] / the classes), 1.8.3
    local twoRows = pageKey == "buffs" or pageKey == "cooldowns"
    list:SetPoint("TOPLEFT", 12, twoRows and -122 or -98)
    list:SetPoint("BOTTOMRIGHT", -12, 30)

    local empty = Text(list, "GameFontDisable", "Nothing to track for this class.")
    empty:SetPoint("TOPLEFT", 8, -8)

    local function RefreshList()
        local class = selectedClass[pageKey]
        for c, b in pairs(classButtons) do
            if c == class then b:LockHighlight() else b:UnlockHighlight() end
        end
        local entries = {}
        for _, e in ipairs(ClassTable(pageKey)[class] or {}) do
            if not e.hidden then entries[#entries + 1] = e end
        end
        empty:SetShown(#entries == 0 and not ((pageKey == "buffs" and (class == "ROGUE" or class == "GENERAL" or class == "RACIALS"))
            or (pageKey == "cooldowns" and (class == "GENERAL" or class == "PROFESSIONS"))))
        -- Cooldowns > Racials: grouped by race (a title, then its cooldowns), Alliance races on the
        -- left (Skyborne last: both factions), Horde races on the right
        local grouped = pageKey == "cooldowns" and class == "RACIALS"
        local spots, heads = {}, {}
        if grouped then
            local HORDE = { Orc = true, Undead = true, Tauren = true, Troll = true }
            local colY, last = { 0, 0 }, { nil, nil }
            local order = {}
            for _, e in ipairs(entries) do if not HORDE[e.race] and e.race ~= "Skyborne" then order[#order + 1] = e end end
            for _, e in ipairs(entries) do if e.race == "Skyborne" then order[#order + 1] = e end end
            for _, e in ipairs(entries) do if HORDE[e.race] then order[#order + 1] = e end end
            entries = order
            for i, e in ipairs(entries) do
                local col = HORDE[e.race] and 2 or 1
                if last[col] ~= e.race then
                    if last[col] then colY[col] = colY[col] - 8 end
                    heads[#heads + 1] = { text = e.race or "", x = col == 1 and 4 or 380, y = colY[col] }
                    colY[col] = colY[col] - 22
                    last[col] = e.race
                end
                spots[i] = { x = col == 1 and 4 or 380, y = colY[col] }
                colY[col] = colY[col] - 28
            end
        end
        -- Cooldowns > a class: two columns (first half on the left, the rest on the right)
        if pageKey == "cooldowns" and not grouped and class ~= "GENERAL" and #entries > 0 then
            local half = math.ceil(#entries / 2)
            for i = 1, #entries do
                local col = i <= half and 1 or 2
                local r = col == 1 and i or (i - half)
                spots[i] = { x = col == 1 and 4 or 380, y = -(r - 1) * 28 }
            end
        end
        raceHeads = raceHeads or {}
        for i, h in ipairs(heads) do
            local fs = raceHeads[i]
            if not fs then fs = Text(list, "GameFontNormal", ""); raceHeads[i] = fs end
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", h.x + 2, h.y - 2)
            fs:SetText(h.text)
            fs:Show()
        end
        for i = #heads + 1, #raceHeads do raceHeads[i]:Hide() end
        ns.racialHeads = raceHeads
        for i, entry in ipairs(entries) do
            local row = rows[i]
            if not row then
                row = CreateFrame("Frame", nil, list)
                row:SetSize(540, 26)
                row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
                row.check:SetSize(24, 24)
                row.check:SetPoint("LEFT")
                row.icon = row:CreateTexture(nil, "ARTWORK")
                row.icon:SetSize(22, 22)
                row.icon:SetPoint("LEFT", row.check, "RIGHT", 4, 0)
                row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                row.name = Text(row, "GameFontHighlight")
                row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
                row.note = Text(row, "GameFontHighlightSmall")
                row.note:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
                rows[i] = row
            end
            local icon, name, note
            if pageKey == "buffs" then icon, name, note = BuffRowInfo(entry)
            elseif pageKey == "cooldowns" then
                local id = ns.CooldownKnownSpell(entry.spell, entry.name) or entry.spell
                icon = id and ns.SpellTexture(id) or 134400
                name = (entry.spell and ns.SpellName(entry.spell)) or entry.name or entry.key
                note = ""
            else icon, name, note = ProcRowInfo(entry) end
            row:ClearAllPoints()
            if spots[i] then
                row:SetPoint("TOPLEFT", spots[i].x, spots[i].y)
                row:SetWidth(360)
            else
                row:SetPoint("TOPLEFT", 4, -(i - 1) * 28)
                row:SetWidth(540)
            end
            row.icon:SetTexture(icon or 134400)
            row.name:SetText(name)
            row.note:SetText(note)
            if pageKey == "buffs" then
                row.check:SetChecked(ns.IsBuffEnabled(class, entry.key))
                row.check:SetScript("OnClick", function(self)
                    ns.SetBuffEnabled(class, entry.key, self:GetChecked())
                    RefreshList() -- radio groups may have changed
                end)
            elseif pageKey == "cooldowns" then
                row.check:SetChecked(ns.IsCooldownEnabled(class, entry.key))
                row.check:SetScript("OnClick", function(self)
                    ns.SetCooldownEnabled(class, entry.key, self:GetChecked() and true or false)
                end)
            else
                row.check:SetChecked(ns.IsProcEnabled(class, entry.key))
                row.check:SetScript("OnClick", function(self)
                    ns.SetProcEnabled(class, entry.key, self:GetChecked())
                end)
            end
            row:Show()
        end
        for i = #entries + 1, #rows do rows[i]:Hide() end
        if ns.SkinNewOptionWidgets then ns.SkinNewOptionWidgets() end
    end

    local prev
    local tabs = {}
    if pageKey == "buffs" or pageKey == "cooldowns" then tabs[1] = "GENERAL"; tabs[2] = "RACIALS" end -- Racials second (1.8.3)
    if pageKey == "cooldowns" then tabs[#tabs + 1] = "PROFESSIONS" end -- then Professions (1.8.3)
    for _, c in ipairs(ns.CLASS_ORDER) do tabs[#tabs + 1] = c end
    for _, class in ipairs(tabs) do
        local b = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
        b:SetSize(62, 22)
        b:SetText(ClassLabel(class))
        local fs = b:GetFontString()
        if fs then
            fs:SetFontObject("GameFontHighlightSmall")
            local w = fs:GetStringWidth() -- longer names ("Professions") get a wider button
            if type(w) == "number" and w + 14 > 62 then b:SetWidth(w + 14) end
        end
        local firstClass = twoRows and class == ns.CLASS_ORDER[1]
        if firstClass then b:SetPoint("TOPLEFT", 10, -90) -- the classes start the second row
        elseif prev then b:SetPoint("LEFT", prev, "RIGHT", 2, 0) else b:SetPoint("TOPLEFT", 10, -66) end
        b:SetScript("OnClick", function()
            selectedClass[pageKey] = class
            RefreshList()
        end)
        classButtons[class] = b
        prev = b
        ns.subTabOrder = ns.subTabOrder or {}
        ns.subTabOrder[pageKey] = tabs -- sub-tab order per page, for the tests
        ns.subTabButtons = ns.subTabButtons or {}
        ns.subTabButtons[pageKey] = classButtons
    end

    local footer = NoNote(page)
    footer:SetPoint("BOTTOMLEFT", 16, 12)
    -- On/off switch for the whole section
    local master
    if pageKey == "buffs" then
        master = MakeCheck(page, "Show buff reminders", function() return ns.db.showBuffs end,
            function(v) ns.db.showBuffs = v; ns.UpdateMovers(); ns.RequestBuffUpdate() end)
    elseif pageKey == "cooldowns" then
        master = MakeCheck(page, "Show the cooldown tracker", function() return ns.db.cooldowns.enabled end,
            function(v) ns.db.cooldowns.enabled = v; ns.UpdateMovers(); ns.UpdateCooldowns() end)
    else
        master = MakeCheck(page, "Show proc alerts", function() return ns.db.showProcs end,
            function(v) ns.db.showProcs = v; ns.UpdateMovers(); ns.RunOutOfCombat("procs", function()
                ns.UpdateProcSlots(); ns.LayoutProcs()
            end) end)
    end
    local pageTitle = Text(page, "GameFontNormalLarge",
        (pageKey == "buffs" and "Buff reminders") or (pageKey == "cooldowns" and "Cooldown tracker") or "Proc alerts")
    pageTitle:SetPoint("TOPLEFT", 16, -12)
    master:SetPoint("TOPLEFT", pageTitle, "BOTTOMLEFT", -4, -6)
    if pageKey == "buffs" then ns.buffsMasterCheck = master
    elseif pageKey == "cooldowns" then ns.cooldownsMasterCheck = master
    else ns.procsMasterCheck = master end
    if pageKey == "procs" then
        -- How proc icons look (moved here from the General tab)
        local glow = MakeCheck(page, "Pulsing glow", function() return ns.db.procGlow end,
            function(v) ns.db.procGlow = v; ns.ApplyLayout() end)
        glow:SetPoint("LEFT", master.labelText, "RIGHT", 30, 0)
        ns.procGlowCheck = glow
        local arcs = MakeCheck(page, "Spell arcs", function() return ns.db.procArcs end,
            function(v) ns.db.procArcs = v; ns.ApplyLayout() end)
        arcs:SetPoint("LEFT", glow.labelText, "RIGHT", 30, 0)
        ns.procArcsCheck = arcs
        local arcsOnly = MakeCheck(page, "Arcs only (no icons)", function() return ns.db.procHideIcons end,
            function(v) ns.db.procHideIcons = v; ns.ApplyLayout() end)
        arcsOnly:SetPoint("LEFT", arcs.labelText, "RIGHT", 30, 0)
        ns.procArcsOnlyCheck = arcsOnly
    end

    -- Class-specific settings shown under the checkbox list
    local extras = (pageKey == "buffs" and {
        GENERAL = ns.BuildGeneralBuffExtras(list),
        ROGUE = ns.BuildRogueExtras(list),
        RACIALS = ns.BuildSkyborneExtras(list),
    }) or (pageKey == "cooldowns" and { GENERAL = ns.BuildCooldownGeneralExtras(list),
        PROFESSIONS = ns.BuildProfessionExtras(list) }) or {}
    if pageKey == "procs" then
        -- Every class with procs gets a "Proc sounds" section
        for _, c in ipairs(ns.CLASS_ORDER) do
            if ns.PROCS[c] and #ns.PROCS[c] > 0 then extras[c] = ns.BuildProcSoundExtras(list, c) end
        end
    end
    local function RefreshAll()
        RefreshList()
        local class = selectedClass[pageKey]
        local count = 0
        for _, e in ipairs(ClassTable(pageKey)[class] or {}) do
            if not e.hidden then count = count + 1 end
        end
        for c, box in pairs(extras) do
            box:ClearAllPoints()
            box:SetPoint("TOPLEFT", list, "TOPLEFT", 4, -(count * 28 + (count > 0 and 14 or 0)))
            box:SetShown(c == class)
            if c == class then box.Refresh() end
        end
    end
    for _, b in pairs(classButtons) do
        local old = b:GetScript("OnClick")
        b:SetScript("OnClick", function(...) old(...); RefreshAll() end)
    end
    refreshers[#refreshers + 1] = RefreshAll
    -- For search: open a sub-tab, and name the sub-tab a section belongs to
    page.fbpSelect = function(class) selectedClass[pageKey] = class; RefreshAll() end
    for c, box in pairs(extras) do
        box.fbpShow = function() page.fbpSelect(c) end
        box.fbpName = ClassLabel(c)
    end
end

-- A sound picker: Blizzard dropdown menu when available, a cycling button otherwise.
-- list() gives the sounds (built when the menu opens, so new ones show up), current() the chosen
-- one's key, set(key) changes it, label() the chosen one's name.
local function MakeSoundPicker(parent, items, list, current, set, label)
    local ok, dd = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    if ok and dd and dd.SetupMenu then
        dd:SetWidth(180)
        dd:SetupMenu(function(_, root)
            for _, snd in ipairs(list()) do
                root:CreateRadio(snd.label,
                    function() return current() == snd.key end,
                    function() set(snd.key) end)
            end
        end)
        items[#items + 1] = { Refresh = function() if dd.GenerateMenu then dd:GenerateMenu() end end }
        return dd, 180
    end
    local cycle = MakeButton(parent, "", 180, nil)
    cycle:SetScript("OnClick", function(self)
        local all, nextIndex = list(), 1
        for i, snd in ipairs(all) do
            if snd.key == current() then nextIndex = i % #all + 1 end
        end
        set(all[nextIndex].key)
        self:SetText(label())
    end)
    items[#items + 1] = { Refresh = function() cycle:SetText(label()) end }
    return cycle, 180
end

local function MakeProcSoundPicker(parent, procKey, items)
    return MakeSoundPicker(parent, items, ns.AllProcSounds,
        function() return ns.ProcSoundChoice(procKey).key end,
        function(key) ns.SetProcSound(procKey, key) end,
        function() return ns.ProcSoundChoice(procKey).label end)
end

-- Procs > class: a sound choice for each of the class's procs
function ns.BuildProcSoundExtras(parent, class)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(600, 200)
    local items = {}
    local h = Text(box, "GameFontNormalLarge", "Proc sounds")
    h:SetPoint("TOPLEFT", 0, 0)
    local prev = h
    for _, proc in ipairs(ns.PROCS[class] or {}) do
        do
            local icon = box:CreateTexture(nil, "ARTWORK")
            icon:SetSize(22, 22)
            icon:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -12)
            icon:SetTexture(ns.SpellTexture(proc.auras[1] or proc.usable) or 134400)
            icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            local label = Text(box, "GameFontHighlight", ns.SpellName(proc.auras[1] or proc.usable) or proc.label)
            label:SetPoint("LEFT", icon, "RIGHT", 8, 0)
            label:SetWidth(200)
            label:SetJustifyH("LEFT")
            label:SetWordWrap(false)
            local picker, width = MakeProcSoundPicker(box, proc.key, items)
            picker:SetPoint("LEFT", icon, "RIGHT", 214, 0)
            local play = MakeButton(box, "Play", 60, function() ns.PreviewProcSound(proc.key) end)
            play:SetPoint("LEFT", picker, "LEFT", width + 8, 0)
            if proc.stacks and proc.stacks > 0 then
                -- The game's aura sounds can't wait for a stack count
                local n = NoNote(box)
                n:SetPoint("LEFT", play, "RIGHT", 8, 0)
            end
            prev = icon
        end
    end
    local tip = NoNote(box)
    tip:SetJustifyH("LEFT")
    tip:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -14)
    box.Refresh = function()
        for _, it in ipairs(items) do it.Refresh() end
    end
    box:Hide()
    return box
end

---------------------------------------------------------------------------
-- Utilities page
---------------------------------------------------------------------------
local function BuildUtilities(page)
    local items = {}
    local function Check(label, get, set)
        local c = MakeCheck(page, label, get, set)
        items[#items + 1] = c
        return c
    end

    -- Left column: flight, minimap
    local h1 = Text(page, "GameFontNormalLarge", "Flight timer")
    h1:SetPoint("TOPLEFT", 16, -12)
    local c1 = Check("Show a timer while flying", function() return ns.db.utilities.flight end,
        function(v) ns.db.utilities.flight = v; ns.UpdateMovers() end)
    c1:SetPoint("TOPLEFT", h1, "BOTTOMLEFT", -4, -6)
    local routes = Text(page, "GameFontDisableSmall")
    routes:SetPoint("TOPLEFT", c1, "BOTTOMLEFT", 4, -4)
    routes:SetWidth(270)
    routes:SetJustifyH("LEFT")
    local showRoutes = MakeButton(page, "Learned routes", 130, function() ns.ToggleRouteWindow() end)
    showRoutes:SetPoint("TOPLEFT", routes, "BOTTOMLEFT", 0, -8)
    ns.showRoutesButton = showRoutes
    local forget = MakeButton(page, "Forget learned times", 140, function() ns.ForgetFlights() end)
    forget:SetPoint("LEFT", showRoutes, "RIGHT", 6, 0)
    local c2 = Check("At flight masters, list which routes are timed", function() return ns.db.utilities.flightMasterList end,
        function(v) ns.db.utilities.flightMasterList = v; if not v then ns.HideFlightMasterList() end end)
    c2:SetPoint("TOPLEFT", showRoutes, "BOTTOMLEFT", -4, -6)
    ns.flightMasterCheck = c2

    -- Loot sparkles (Sparkles.lua)
    local h3 = Text(page, "GameFontNormalLarge", "Loot sparkles")
    h3:SetPoint("TOPLEFT", c2, "BOTTOMLEFT", 4, -16)
    local function Sp() return ns.db.utilities.sparkles end
    local sq = Check("Sparkles on lootable quest items", function() return Sp().quest end,
        function(v) Sp().quest = v; ns.ApplyQuestSparkles() end)
    sq:SetPoint("TOPLEFT", h3, "BOTTOMLEFT", -4, -6)
    local sh = Check("Herbs", function() return Sp().herbs end,
        function(v) Sp().herbs = v; ns.ApplyNodeSparkles() end)
    sh:SetPoint("TOPLEFT", sq, "BOTTOMLEFT", 0, -2)
    local so = Check("Ore veins", function() return Sp().ore end,
        function(v) Sp().ore = v; ns.ApplyNodeSparkles() end)
    so:SetPoint("LEFT", sh.labelText, "RIGHT", 20, 0)
    local sb = Check("Quest objects", function() return Sp().objects end,
        function(v) Sp().objects = v; ns.ApplyNodeSparkles() end)
    sb:SetPoint("LEFT", so.labelText, "RIGHT", 20, 0)
    local sl = Check("Outline the node (instead of a star)", function() return Sp().outline end,
        function(v) Sp().outline = v; ns.UpdateNodeSparkle() end)
    sl:SetPoint("TOPLEFT", sh, "BOTTOMLEFT", 0, -2)
    HoverTip(sl, "The game outlines the herb, vein or quest object you'd interact with, in its real shape. "
        .. "Quest items keep their sparkles: the outline is only on while you're at a node.")
    ns.sparkleChecks = { sq, sh, so, sb, sl }
    local leftBottom = 298 -- where the left column ends


    refreshers[#refreshers + 1] = function()
        local count = ns.FlightRouteCount()
        routes:SetText(count == 0 and "No routes learned yet. Each new route is timed the first time you fly it."
            or (count .. " route" .. (count == 1 and "" or "s") .. " learned (shared by all your characters)."))
    end

    -- Demon button (Warlocks only), full width under the two columns
    if ns.playerClass == "WARLOCK" then
        local demon = ns.BuildWarlockExtras(page)
        demon:SetPoint("TOPLEFT", page, "TOPLEFT", 16, -leftBottom)
        demon:Show()
        demon.fbpName = "Demon button"
        refreshers[#refreshers + 1] = demon.Refresh
    end

    local note = NoNote(page)
    note:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 16, 12)
end

---------------------------------------------------------------------------
-- Trinkets page: on/off, which slot, swap back, and a checkbox per trinket by situation
---------------------------------------------------------------------------
local selectedTrinketCat = "mount"

local function BuildTrinkets(page)
    local items = {}
    local h1 = Text(page, "GameFontNormalLarge", "Situational trinkets")
    h1:SetPoint("TOPLEFT", 16, -12)
    local sub = NoNote(page)
    sub:SetPoint("TOPLEFT", h1, "BOTTOMLEFT", 0, -4)
    sub:SetWidth(600)
    sub:SetJustifyH("LEFT")

    local c1 = MakeCheck(page, "Show trinket reminders", function() return ns.db.trinkets.enabled end,
        function(v) ns.db.trinkets.enabled = v; ns.UpdateMovers(); ns.RequestBuffUpdate() end)
    c1:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", -4, -8)
    local c2 = MakeCheck(page, "Remind me to put my old trinket back afterwards",
        function() return ns.db.trinkets.swapBack end,
        function(v) ns.db.trinkets.swapBack = v; ns.RequestBuffUpdate() end)
    c2:SetPoint("LEFT", c1.labelText, "RIGHT", 30, 0)
    items[#items + 1] = c1; items[#items + 1] = c2

    -- Default slot (pick one), then a lock per slot: a locked slot is never swapped
    local RefreshList
    local slotLabel = Text(page, "GameFontHighlight", "Default slot:")
    slotLabel:SetPoint("TOPLEFT", c1, "BOTTOMLEFT", 4, -10)
    local prevSlot
    for _, slot in ipairs({ 13, 14 }) do
        local c = MakeCheck(page, ns.TrinketSlotLabel(slot), function() return ns.db.trinkets.slot == slot end,
            function()
                ns.db.trinkets.slot = slot
                for _, it in ipairs(items) do it.Refresh() end
                RefreshList()
                ns.RequestBuffUpdate()
            end)
        if prevSlot then c:SetPoint("LEFT", prevSlot.labelText, "RIGHT", 16, 0) else c:SetPoint("LEFT", slotLabel, "RIGHT", 10, 0) end
        items[#items + 1] = c
        prevSlot = c
    end
    ns.trinketLockChecks = {}
    for i, slot in ipairs({ 13, 14 }) do
        local c = MakeCheck(page, "Lock slot " .. (slot - 12), function() return ns.IsTrinketSlotLocked(slot) end,
            function(v) ns.SetTrinketSlotLocked(slot, v); RefreshList() end)
        c:SetPoint("LEFT", prevSlot.labelText, "RIGHT", i == 1 and 30 or 16, 0)
        items[#items + 1] = c
        ns.trinketLockChecks[slot] = c
        prevSlot = c
    end
    local slotNote = NoNote(page)
    slotNote:SetPoint("TOPLEFT", slotLabel, "BOTTOMLEFT", 0, -10)
    slotNote:SetWidth(690)
    slotNote:SetJustifyH("LEFT")

    -- Situation sub-tabs, two rows
    local catButtons, rows = {}, {}
    local list = CreateFrame("Frame", nil, page)
    for i, cat in ipairs(ns.TRINKET_CATEGORIES) do
        local b = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
        b:SetSize(100, 22)
        b:SetText(cat.label)
        local fs = b:GetFontString()
        if fs then fs:SetFontObject("GameFontHighlightSmall") end
        local col, row = (i - 1) % 6, math.floor((i - 1) / 6)
        b:SetPoint("TOPLEFT", slotNote, "BOTTOMLEFT", -6 + col * 102, -10 - row * 24)
        b:SetScript("OnClick", function() selectedTrinketCat = cat.key; RefreshList() end)
        catButtons[cat.key] = b
    end
    list:SetPoint("TOPLEFT", slotNote, "BOTTOMLEFT", -4, -60)
    list:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -12, 22)

    -- This situation's slot: Default / Slot 1 / Slot 2 (pick one)
    local catRow = CreateFrame("Frame", nil, list)
    catRow:SetSize(680, 24)
    catRow:SetPoint("TOPLEFT", 0, 0)
    local catLabel = Text(catRow, "GameFontHighlight")
    catLabel:SetPoint("LEFT", 4, 0)
    local catChecks, catNote = {}, nil
    local prevCat
    for _, choice in ipairs({ { nil, "Default" }, { 13, "Slot 1 (top)" }, { 14, "Slot 2 (bottom)" } }) do
        local slot = choice[1]
        local c = CreateFrame("CheckButton", nil, catRow, "UICheckButtonTemplate") -- not searchable: changes per tab
        c:SetSize(24, 24)
        c.labelText = Text(c, "GameFontHighlight", choice[2])
        c.labelText:SetPoint("LEFT", c, "RIGHT", 4, 0)
        c:SetScript("OnClick", function() ns.SetTrinketCatSlot(selectedTrinketCat, slot); RefreshList() end)
        if prevCat then c:SetPoint("LEFT", prevCat.labelText, "RIGHT", 16, 0) else c:SetPoint("LEFT", catLabel, "RIGHT", 8, 0) end
        catChecks[#catChecks + 1] = { check = c, slot = slot }
        prevCat = c
    end
    catNote = Text(catRow, "GameFontDisableSmall")
    catNote:SetPoint("LEFT", prevCat.labelText, "RIGHT", 14, 0)
    ns.trinketCatChecks, ns.trinketCatLabel, ns.trinketCatNote = catChecks, catLabel, catNote

    RefreshList = function()
        if not catLabel then return end -- still building
        for key, b in pairs(catButtons) do
            if key == selectedTrinketCat then b:LockHighlight() else b:UnlockHighlight() end
        end
        local catName = selectedTrinketCat
        for _, c in ipairs(ns.TRINKET_CATEGORIES) do if c.key == selectedTrinketCat then catName = c.label end end
        catLabel:SetText(catName .. " goes in:")
        local own = ns.TrinketCatSlot(selectedTrinketCat)
        for _, cc in ipairs(catChecks) do cc.check:SetChecked(cc.slot == own) end
        local def = ns.db.trinkets.slot == 14 and 2 or 1
        catChecks[1].check.labelText:SetText("Default (slot " .. def .. ")")
        local want = own or (def == 2 and 14 or 13)
        local other = want == 13 and 14 or 13
        if ns.IsTrinketSlotLocked(want) and ns.IsTrinketSlotLocked(other) then
            catNote:SetText("|cffff5555Both slots are locked.|r")
        elseif ns.IsTrinketSlotLocked(want) then
            catNote:SetText("|cffffd100Slot " .. (want - 12) .. " is locked: slot " .. (other - 12) .. " is used.|r")
        else
            catNote:SetText("")
        end
        local n = 0
        for _, entry in ipairs(ns.TRINKETS) do
            if entry.cat == selectedTrinketCat then
                n = n + 1
                local row = rows[n]
                if not row then
                    row = CreateFrame("Frame", nil, list)
                    row:SetSize(620, 26)
                    row:SetPoint("TOPLEFT", 0, -26 - (n - 1) * 26) -- under the slot row
                    row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
                    row.check:SetSize(24, 24)
                    row.check:SetPoint("LEFT")
                    row.icon = row:CreateTexture(nil, "ARTWORK")
                    row.icon:SetSize(22, 22)
                    row.icon:SetPoint("LEFT", row.check, "RIGHT", 4, 0)
                    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                    row.name = Text(row, "GameFontHighlight")
                    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
                    row.name:SetWidth(230)
                    row.name:SetJustifyH("LEFT")
                    row.name:SetWordWrap(false)
                    row.note = Text(row, "GameFontHighlightSmall")
                    row.note:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
                    row.note:SetWidth(270)
                    row.note:SetJustifyH("LEFT")
                    row.note:SetWordWrap(false)
                    row.status = Text(row, "GameFontHighlightSmall")
                    row.status:SetPoint("RIGHT", row, "RIGHT", 0, 0)
                    rows[n] = row
                end
                row.icon:SetTexture(ns.TrinketIcon(entry))
                row.name:SetText(ns.TrinketName(entry))
                row.note:SetText("")
                HoverTip(row.check, entry.note)
                row.status:SetText(ns.TrinketStatus(entry))
                row.check:SetChecked(ns.IsTrinketEnabled(entry.key))
                row.check:SetScript("OnClick", function(self) ns.SetTrinketEnabled(entry.key, self:GetChecked()) end)
                row:Show()
            end
        end
        for i = n + 1, #rows do rows[i]:Hide() end
        if ns.SkinNewOptionWidgets then ns.SkinNewOptionWidgets() end
    end

    refreshers[#refreshers + 1] = function()
        for _, it in ipairs(items) do it.Refresh() end
        RefreshList()
    end
    page.fbpSelect = function(cat) selectedTrinketCat = cat; RefreshList() end -- used by Search

    local note = NoNote(page)
    note:SetJustifyH("LEFT")
    note:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 16, 12)
end

---------------------------------------------------------------------------
-- Group buffs page: buffs for the party. Sub-tabs for the classes that have them.
---------------------------------------------------------------------------
local selectedGroupClass

local function BuildGroup(page)
    local items = {}
    local h1 = Text(page, "GameFontNormalLarge", "Group buffs")
    h1:SetPoint("TOPLEFT", 16, -12)
    local sub = NoNote(page)
    sub:SetPoint("TOPLEFT", h1, "BOTTOMLEFT", 0, -4)
    sub:SetJustifyH("LEFT")

    local c1 = MakeCheck(page, "Remind me to buff my party", function() return ns.db.group.enabled end,
        function(v) ns.db.group.enabled = v; ns.RequestBuffUpdate() end)
    c1:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", -4, -8)
    local c2 = MakeCheck(page, "Include pets", function() return ns.db.group.pets end,
        function(v) ns.db.group.pets = v; ns.RequestBuffUpdate() end)
    c2:SetPoint("LEFT", c1.labelText, "RIGHT", 30, 0)
    local c3 = MakeCheck(page, "Use party-wide spells and Greater Blessings when I have the reagent",
        function() return ns.db.group.useGroupSpells end,
        function(v) ns.db.group.useGroupSpells = v; ns.RequestBuffUpdate() end)
    c3:SetPoint("TOPLEFT", c1, "BOTTOMLEFT", 0, -2)

    -- Preview: a fake party or raid, to set things up before a real group
    local pParty = MakeButton(page, "Preview party", 110, function() ns.StartPreview("party"); ns.RefreshOptions() end)
    pParty:SetPoint("TOPLEFT", c3, "BOTTOMLEFT", 2, -8)
    local pRaid = MakeButton(page, "Preview raid", 110, function() ns.StartPreview("raid"); ns.RefreshOptions() end)
    pRaid:SetPoint("LEFT", pParty, "RIGHT", 4, 0)
    local pStop = MakeButton(page, "Stop preview", 110, function() ns.StopPreview(); ns.RefreshOptions() end)
    pStop:SetPoint("LEFT", pRaid, "RIGHT", 4, 0)
    local pFrames = MakeCheck(page, "Show fake unit frames", function() return ns.db.group.previewFrames end,
        function(v) ns.db.group.previewFrames = v; ns.UpdatePreviewFrames() end)
    pFrames:SetPoint("LEFT", pStop, "RIGHT", 12, 0)
    ns.previewFramesCheck = pFrames
    local pStatus = Text(page, "GameFontHighlightSmall", "")
    pStatus:SetPoint("TOPLEFT", pParty, "BOTTOMLEFT", 0, -4)
    pStatus:SetWidth(600)
    pStatus:SetJustifyH("LEFT")
    ns.previewStatus = pStatus
    refreshers[#refreshers + 1] = function()
        local kind, members = ns.PreviewKind(), ns.PreviewMembers()
        pStop:SetEnabled(kind ~= nil)
        if not kind then
            pStatus:SetText("")
            return
        end
        local mySub = ns.PreviewMySub() or 1
        local mine, counts, order = {}, {}, {}
        for _, m in ipairs(members) do
            if not m.pet then
                if not counts[m.class] then counts[m.class] = 0; order[#order + 1] = m.class end
                counts[m.class] = counts[m.class] + 1
                if m.sub == mySub then mine[#mine + 1] = ClassLabel(m.class) .. (m.tank and " (tank)" or "") end
            end
        end
        local line = "|cffffd100" .. (kind == "raid" and ("Fake raid, you're in group " .. mySub) or "Fake party") ..
            ":|r " .. table.concat(mine, ", ")
        if kind == "raid" then
            local parts = {}
            for _, c in ipairs(order) do parts[#parts + 1] = ClassLabel(c) .. " " .. counts[c] end
            line = line .. "\n|cffffd100Whole raid:|r " .. table.concat(parts, ", ")
        end
        pStatus:SetText(line)
    end

    -- Class sub-tabs
    local panels, tabBtns = {}, {}
    local function ShowClass(class)
        selectedGroupClass = class
        for c, p in pairs(panels) do p:SetShown(c == class) end
        for c, b in pairs(tabBtns) do
            if c == class then b:LockHighlight() else b:UnlockHighlight() end
        end
    end
    local prev
    for _, class in ipairs(ns.GROUP_BUFF_CLASSES) do
        local b = MakeButton(page, ClassLabel(class), 90, function() ShowClass(class) end)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", pParty, "BOTTOMLEFT", 0, -36) end
        tabBtns[class] = b
        prev = b
        local panel = CreateFrame("Frame", nil, page)
        panel:SetPoint("TOPLEFT", pParty, "BOTTOMLEFT", -2, -66)
        panel:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -8, 8)
        panel:Hide()
        panel.fbpShow = function() ShowClass(class) end
        panel.fbpName = ClassLabel(class)
        panels[class] = panel
    end
    ns.groupPanels = panels -- used by Search

    -- Priest, Mage, Druid: a checkbox per buff
    for class, list in pairs(ns.GROUP_BUFFS) do
        local panel, last = panels[class], nil
        for _, entry in ipairs(list) do
            local c = MakeCheck(panel, entry.label, function() return ns.IsGroupBuffEnabled(entry.key) end,
                function(v) ns.SetGroupBuffEnabled(entry.key, v) end)
            if last then c:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -2) else c:SetPoint("TOPLEFT", 4, 0) end
            items[#items + 1] = c
            last = c
            if entry.mana then
                local n = NoNote(panel)
                n:SetPoint("LEFT", c.labelText, "RIGHT", 8, 0)
            end
        end
        if class == "DRUID" then
            local l = Text(panel, "GameFontHighlight", "Tanks, if nobody in the party is marked as tank (names, separated by commas):")
            l:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 4, -14)
            local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
            box:SetSize(300, 22)
            box:SetAutoFocus(false)
            box:SetMaxLetters(200)
            box:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 4, -6)
            local function save(self)
                ns.db.group.tankNames = self:GetText() or ""
                self:ClearFocus()
                ns.RequestBuffUpdate()
            end
            box:SetScript("OnEnterPressed", save)
            box:SetScript("OnEditFocusLost", function(self) ns.db.group.tankNames = self:GetText() or ""; ns.RequestBuffUpdate() end)
            box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
            refreshers[#refreshers + 1] = function() box:SetText(ns.db.group.tankNames or "") end
            ns.groupTankBox = box
            local n = NoNote(panel)
            n:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -4, -6)
        end
    end

    -- Warlock: Soulstone (1.8.2)
    do
        local panel = panels.WARLOCK
        local SS = function() return ns.db.group.soulstone end
        local c = MakeCheck(panel, "Keep my Soulstone on someone in the group", function() return SS().enabled end,
            function(v) SS().enabled = v; ns.RequestBuffUpdate() end)
        c:SetPoint("TOPLEFT", 4, 0)
        c.icon = panel:CreateTexture(nil, "ARTWORK") -- on the panel: menu skins strip a checkbox's own textures
        rawset(c.icon, "fbpOwn", true)
        c.icon:SetSize(20, 20)
        c.icon:SetPoint("LEFT", c, "RIGHT", 2, 0)
        c.icon:SetTexture(C_Item.GetItemIconByID(ns.SOULSTONE.items[1]) or ns.SOULSTONE.icon)
        c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        c.labelText:ClearAllPoints()
        c.labelText:SetPoint("LEFT", c.icon, "RIGHT", 6, 0)
        HoverTip(c, "While you're in a group: an icon in the buff row when your Soulstone isn't on anyone, or is "
            .. "running out. Click puts it on the first of: the names below, a healer, you. With no soulstone "
            .. "in your bags, the click creates one first.")
        local c2 = MakeCheck(panel, "Only in dungeons and raids", function() return SS().instancesOnly end,
            function(v) SS().instancesOnly = v; ns.RequestBuffUpdate() end)
        c2:SetPoint("TOPLEFT", c, "BOTTOMLEFT", 26, -2)
        items[#items + 1] = c; items[#items + 1] = c2
        local l = Text(panel, "GameFontHighlight", "Soulstone these players first (names, separated by commas):")
        l:SetPoint("TOPLEFT", c2, "BOTTOMLEFT", 4, -14)
        local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
        box:SetSize(300, 22)
        box:SetAutoFocus(false)
        box:SetMaxLetters(200)
        box:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 4, -6)
        local function save(self)
            SS().names = self:GetText() or ""
            ns.RequestBuffUpdate()
        end
        box:SetScript("OnEnterPressed", function(self) save(self); self:ClearFocus() end)
        box:SetScript("OnEditFocusLost", save)
        box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        refreshers[#refreshers + 1] = function() box:SetText(SS().names or "") end
        ns.soulstoneChecks, ns.soulstoneNameBox = { enabled = c, instances = c2 }, box
    end

    -- Paladin: one row per Blessing, one checkbox per class. A class gets one Blessing from you.
    do
        local panel = panels.PALADIN
        local COL, LABEL_W = 52, 150
        for i, class in ipairs(ns.CLASS_ORDER) do
            local h = Text(panel, "GameFontHighlightSmall", ClassLabel(class))
            h:SetWidth(COL)
            h:SetJustifyH("CENTER")
            h:SetPoint("TOPLEFT", LABEL_W + (i - 1) * COL, 0)
        end
        ns.blessingChecks = {}
        local byKey = {}
        for _, e in ipairs(ns.BUFFS.PALADIN) do byKey[e.key] = e end
        local grid = {}
        local function RefreshGrid()
            for _, cell in ipairs(grid) do cell.check:SetChecked(ns.BlessingForClass(cell.class) == cell.key) end
        end
        for r, key in ipairs(ns.BLESSING_KEYS) do
            local y = -18 - (r - 1) * 28
            local label = Text(panel, "GameFontHighlight", byKey[key].label)
            label:SetPoint("TOPLEFT", 4, y - 5)
            label:SetWidth(LABEL_W - 8)
            label:SetJustifyH("LEFT")
            ns.blessingChecks[key] = {}
            for i, class in ipairs(ns.CLASS_ORDER) do
                local c = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
                c:SetSize(24, 24)
                c:SetPoint("TOPLEFT", LABEL_W + (i - 1) * COL + (COL - 24) / 2, y)
                c:SetScript("OnClick", function(self)
                    ns.SetBlessingForClass(class, key, self:GetChecked() and true or false)
                    RefreshGrid() -- one Blessing per class: the others in this column untick
                end)
                grid[#grid + 1] = { check = c, class = class, key = key }
                ns.blessingChecks[key][class] = c
            end
        end
        refreshers[#refreshers + 1] = RefreshGrid
        local n = NoNote(panel)
        n:SetJustifyH("LEFT")
        n:SetPoint("TOPLEFT", 4, -18 - #ns.BLESSING_KEYS * 28 - 6)
    end

    refreshers[#refreshers + 1] = function()
        for _, it in ipairs(items) do it.Refresh() end
    end
    items[#items + 1] = c1; items[#items + 1] = c2; items[#items + 1] = c3
    local function IndexOf(list, v) for i, x in ipairs(list) do if x == v then return i end end end
    ShowClass(selectedGroupClass or (IndexOf(ns.GROUP_BUFF_CLASSES, ns.playerClass) and ns.playerClass) or "PALADIN")
end

---------------------------------------------------------------------------
-- Consumables page: flasks, elixirs and buff potions
---------------------------------------------------------------------------
local function BuildConsumables(page)
    local items = {}
    local C = function() return ns.db.consumables end
    local h1 = Text(page, "GameFontNormalLarge", "Consumables")
    h1:SetPoint("TOPLEFT", 16, -12)
    local sub = NoNote(page)
    sub:SetPoint("TOPLEFT", h1, "BOTTOMLEFT", 0, -4)
    sub:SetJustifyH("LEFT")
    local c1 = MakeCheck(page, "Remind me to use consumables", function() return C().enabled end,
        function(v) C().enabled = v; ns.RequestBuffUpdate() end)
    c1:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", -4, -8)
    local c2 = MakeCheck(page, "Also in the open world (not only dungeons and raids)", function() return C().openWorld end,
        function(v) C().openWorld = v; ns.RequestBuffUpdate() end)
    c2:SetPoint("TOPLEFT", c1, "TOPLEFT", 300, 0)
    items[#items + 1] = c1; items[#items + 1] = c2
    ns.consumableChecks = { enabled = c1, openWorld = c2, slots = {} }

    -- By type (1.8.3): a title per type with its items under it, in two columns
    -- (ns.CONSUMABLE_TYPES says which column; each slot's type is in Data.lua)
    local ROW, TITLE, GAP = 30, 24, 14
    local colX = { 16, 420 }
    local colY = { -96, -96 } -- under the two switches
    local titles = {}
    local function Title(t)
        local col = t.col or 1
        local fs = Text(page, "GameFontNormal", t.label)
        fs:SetPoint("TOPLEFT", page, "TOPLEFT", colX[col], colY[col])
        colY[col] = colY[col] - TITLE
        titles[t.key] = fs
        return col
    end
    -- A row: checkbox, icon, name (hover: the note)
    local function IconRow(col, icon, label, note, get, set)
        local c = MakeCheck(page, label, get, set)
        c:SetPoint("TOPLEFT", page, "TOPLEFT", colX[col] - 4, colY[col])
        colY[col] = colY[col] - ROW
        c.icon = c:GetParent():CreateTexture(nil, "ARTWORK") -- on the page: menu skins strip a checkbox's own textures
        rawset(c.icon, "fbpOwn", true)
        c.icon:SetSize(22, 22)
        c.icon:SetPoint("LEFT", c, "RIGHT", 2, 0)
        c.icon:SetTexture(icon or 134400)
        c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        c.labelText:ClearAllPoints()
        c.labelText:SetPoint("LEFT", c.icon, "RIGHT", 6, 0)
        if note then HoverTip(c, note) end
        items[#items + 1] = c
        return c
    end

    local rows = {}
    for _, t in ipairs(ns.CONSUMABLE_TYPES) do
        local col = Title(t)
        if t.key == "food" then
            -- The buff food reminder (was Buffs > General). Left-click eats, right-click picks the food.
            local food = IconRow(col, ns.FOOD_REMINDER_ICON, "Missing food buff (Well Fed)",
                "Left-click the reminder to eat your chosen buff food; right-click it to pick another from your bags.",
                function() return ns.db.general.food end, function(v) ns.db.general.food = v; ns.RequestBuffUpdate() end)
            local foodInst = MakeCheck(page, "Only in dungeons and raids", function() return ns.db.general.foodInstancesOnly end,
                function(v) ns.db.general.foodInstancesOnly = v; ns.RequestBuffUpdate() end)
            foodInst:SetPoint("TOPLEFT", food, "BOTTOMLEFT", 30, -2)
            colY[col] = colY[col] - 26
            items[#items + 1] = foodInst
            ns.foodChecks = { food = food, instances = foodInst }
        end
        for _, slot in ipairs(ns.CONSUMABLE_SLOTS) do
            if (slot.type or "other") == t.key then
                local c = IconRow(col, C_Item.GetItemIconByID(slot.items[1]), slot.label, slot.note,
                    function() return C().slots[slot.key] == true end,
                    function(v) C().slots[slot.key] = v or nil; ns.RequestBuffUpdate() end)
                c.labelText:SetWidth(130)
                c.labelText:SetJustifyH("LEFT")
                local status = Text(page, "GameFontHighlightSmall", "")
                status:SetPoint("LEFT", c.labelText, "RIGHT", 6, 0)
                rows[#rows + 1] = { slot = slot, status = status }
                ns.consumableChecks.slots[slot.key] = c
            end
        end
        colY[col] = colY[col] - GAP
    end
    ns.consumableTitles = titles

    -- Added by item ID (1.8.4): the bottom of the left column. Title with the ID box and Add on its
    -- line, then up to 4 compact rows (icon, name, On weapon, count, Remove). Rows stay out of Search.
    local addT = Text(page, "GameFontNormal", "Added by ID")
    addT:SetPoint("TOPLEFT", page, "TOPLEFT", colX[1], colY[1] - 4)
    titles.custom = addT
    Searchable(addT, "Added by ID", page)
    local idBox = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
    idBox:SetSize(70, 22)
    idBox:SetAutoFocus(false)
    idBox:SetNumeric(true)
    idBox:SetMaxLetters(9)
    idBox:SetPoint("LEFT", addT, "RIGHT", 12, 0)
    local cStatus = Text(page, "GameFontHighlightSmall", "")
    local function AddIt()
        local ok, err = ns.AddCustomConsumable(idBox:GetText())
        if ok then idBox:SetText(""); cStatus:SetText("") else cStatus:SetText("|cffff6060" .. err .. "|r") end
        idBox:ClearFocus()
        ns.RefreshOptions()
    end
    local cAdd = MakeButton(page, "Add item", 70, AddIt)
    cAdd:SetPoint("LEFT", idBox, "RIGHT", 6, 0)
    HoverTip(cAdd, "Type an item ID and add it: a buff item (food, elixir, scroll...) shows while its buff is missing, "
        .. "an oil or stone while your weapon has no enchant. Tick \"On weapon\" if it goes on the weapon.")
    cStatus:SetPoint("TOPLEFT", addT, "BOTTOMLEFT", 0, -6)
    idBox:SetScript("OnEnterPressed", AddIt)
    idBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local before = #searchables
    local cRows = {}
    local function CEntry(r) return r.index and ns.CustomConsumables()[r.index] end
    for i = 1, ns.MAX_CUSTOM_CONSUMABLES do
        local r = CreateFrame("Frame", nil, page)
        r:SetSize(390, 24)
        r:SetPoint("TOPLEFT", page, "TOPLEFT", colX[1], colY[1] - 4 - TITLE - 14 - (i - 1) * 26)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        rawset(r.icon, "fbpOwn", true)
        r.icon:SetSize(20, 20)
        r.icon:SetPoint("LEFT", 0, 0)
        r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        r.name = Text(r, "GameFontHighlight", "")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.name:SetWidth(128)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.weapon = MakeCheck(r, "On weapon", function() local c = CEntry(r); return c and c.weapon or false end,
            function(v) local c = CEntry(r); if c then c.weapon = v or nil; ns.RequestBuffUpdate() end end)
        r.weapon:SetPoint("LEFT", r.icon, "RIGHT", 138, 0)
        r.count = Text(r, "GameFontHighlightSmall", "")
        r.count:SetPoint("LEFT", r.icon, "RIGHT", 236, 0)
        r.remove = MakeButton(r, "Remove", 62, function()
            if r.index then ns.RemoveCustomConsumable(r.index); ns.RefreshOptions() end
        end)
        r.remove:SetPoint("RIGHT", r, "RIGHT", 0, 0)
        cRows[i] = r
    end
    for j = #searchables, before + 1, -1 do searchables[j] = nil end
    ns.consumableCustomRows, ns.consumableIDBox, ns.consumableAddButton, ns.consumableIDStatus = cRows, idBox, cAdd, cStatus

    refreshers[#refreshers + 1] = function()
        for _, it in ipairs(items) do it.Refresh() end
        for _, r in ipairs(rows) do
            local n = #ns.ConsumableItems("slot_" .. r.slot.key)
            r.status:SetText(n > 0 and ("|cffffd100" .. n .. " in bags|r") or "")
        end
        local list = ns.CustomConsumables()
        for i, r in ipairs(cRows) do
            local c = list[i]
            r.index = c and i or false
            r:SetShown(c ~= nil)
            if c then
                r.icon:SetTexture(C_Item.GetItemIconByID(c.id) or 134400)
                r.name:SetText(C_Item.GetItemNameByID(c.id) or ("item " .. c.id))
                r.weapon.Refresh()
                local n = C_Item.GetItemCount(c.id)
                r.count:SetText(n > 0 and ("|cffffd100" .. n .. " in bags|r") or "")
            end
        end
        if #list >= ns.MAX_CUSTOM_CONSUMABLES then cAdd:Disable() else cAdd:Enable() end
    end
    local note = NoNote(page)
    note:SetJustifyH("LEFT")
    note:SetPoint("BOTTOMLEFT", 16, 12)
end

---------------------------------------------------------------------------
-- Reputation page: XP and reputation bars (Bars.lua)
---------------------------------------------------------------------------
local REP_ROWS, REP_ROW_H = 13, 22

local function BuildReputation(page)
    local items = {}
    local B = function() return ns.db.bars end
    local function Check(label, get, set)
        local c = MakeCheck(page, label, get, set)
        items[#items + 1] = c
        return c
    end
    local function Changed() ns.ApplyLayout(); ns.UpdateBars() end

    -- Left column: switches
    local h1 = Text(page, "GameFontNormalLarge", "XP and reputation bars")
    h1:SetPoint("TOPLEFT", 16, -12)
    local c1 = Check("Show XP and reputation bars", function() return B().enabled end,
        function(v) B().enabled = v; Changed() end)
    c1:SetPoint("TOPLEFT", h1, "BOTTOMLEFT", -4, -6)
    local c2 = Check("Attach under the minimap", function() return B().attach end,
        function(v) B().attach = v; Changed(); if ns.RefreshPositionWindow then ns.RefreshPositionWindow() end end)
    c2:SetPoint("TOPLEFT", c1, "BOTTOMLEFT", 0, -2)
    local n2 = NoNote(page)
    n2:SetPoint("TOPLEFT", c2, "BOTTOMLEFT", 30, 0)
    n2:SetJustifyH("LEFT")
    local c3 = Check("Hide them in combat", function() return B().hideCombat end,
        function(v) B().hideCombat = v; ns.UpdateBars() end)
    c3:SetPoint("TOPLEFT", n2, "BOTTOMLEFT", -30, -4)

    local h2 = Text(page, "GameFontNormalLarge", "Experience")
    h2:SetPoint("TOPLEFT", c3, "BOTTOMLEFT", 4, -16)
    local c4 = Check("Show the XP bar", function() return B().xp end, function(v) B().xp = v; ns.UpdateBars() end)
    c4:SetPoint("TOPLEFT", h2, "BOTTOMLEFT", -4, -6)
    local c5 = Check("Show rested XP", function() return B().rested end, function(v) B().rested = v; ns.UpdateBars() end)
    c5:SetPoint("TOPLEFT", c4, "BOTTOMLEFT", 0, -2)
    local c6 = Check("Hide the XP bar at max level", function() return B().xpHideMax end,
        function(v) B().xpHideMax = v; ns.UpdateBars() end)
    c6:SetPoint("TOPLEFT", c5, "BOTTOMLEFT", 0, -2)

    local h3 = Text(page, "GameFontNormalLarge", "Reputation")
    h3:SetPoint("TOPLEFT", c6, "BOTTOMLEFT", 4, -16)
    local c7 = Check("Track reputations I gain when a slot is free", function() return B().auto end,
        function(v) B().auto = v end)
    c7:SetPoint("TOPLEFT", h3, "BOTTOMLEFT", -4, -6)
    local n7 = NoNote(page)
    n7:SetPoint("TOPLEFT", c7, "BOTTOMLEFT", 30, 0)
    n7:SetJustifyH("LEFT")
    ns.barChecks = { enabled = c1, attach = c2, hideCombat = c3, xp = c4, rested = c5, xpHideMax = c6, auto = c7 }

    -- Right column: the tracked ones, then every reputation
    local X = 410
    local h4 = Text(page, "GameFontNormalLarge", "Tracked reputations")
    h4:SetPoint("TOPLEFT", X, -12)
    local count = Text(page, "GameFontHighlight", "")
    count:SetPoint("LEFT", h4, "RIGHT", 8, 0)
    local tracked = {}
    for i = 1, ns.MAX_REPS do
        local row = CreateFrame("Frame", nil, page)
        row:SetSize(390, 22)
        row:SetPoint("TOPLEFT", h4, "BOTTOMLEFT", 0, -6 - (i - 1) * 24)
        row.name = Text(row, "GameFontHighlight", "")
        row.name:SetPoint("LEFT", 0, 0)
        row.name:SetWidth(200)
        row.name:SetJustifyH("LEFT")
        if row.name.SetWordWrap then row.name:SetWordWrap(false) end
        row.remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.remove:SetSize(64, 20)
        row.remove:SetPoint("RIGHT", 0, 0)
        row.remove:SetText("Remove")
        row.down = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.down:SetSize(50, 20)
        row.down:SetPoint("RIGHT", row.remove, "LEFT", -2, 0)
        row.down:SetText("Down")
        row.up = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.up:SetSize(40, 20)
        row.up:SetPoint("RIGHT", row.down, "LEFT", -2, 0)
        row.up:SetText("Up")
        row.remove:SetScript("OnClick", function() if row.id then ns.SetRepTracked(row.id, false) end end)
        row.up:SetScript("OnClick", function() if row.id then ns.MoveRep(row.id, -1) end end)
        row.down:SetScript("OnClick", function() if row.id then ns.MoveRep(row.id, 1) end end)
        tracked[i] = row
    end

    local h5 = Text(page, "GameFontNormal", "All reputations (tick up to " .. ns.MAX_REPS .. "):")
    h5:SetPoint("TOPLEFT", h4, "BOTTOMLEFT", 0, -6 - ns.MAX_REPS * 24 - 10)
    local list = CreateFrame("Frame", nil, page)
    list:SetSize(390, REP_ROWS * REP_ROW_H)
    list:SetPoint("TOPLEFT", h5, "BOTTOMLEFT", 0, -4)
    list.offset = 0
    local rows = {}
    for i = 1, REP_ROWS do
        local row = CreateFrame("Frame", nil, list)
        row:SetSize(390, REP_ROW_H)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * REP_ROW_H)
        row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        row.check:SetSize(22, 22)
        row.check:SetPoint("LEFT", 0, 0)
        row.name = Text(row, "GameFontHighlight", "")
        row.name:SetPoint("LEFT", row.check, "RIGHT", 4, 0)
        row.name:SetWidth(230)
        row.name:SetJustifyH("LEFT")
        if row.name.SetWordWrap then row.name:SetWordWrap(false) end
        row.standing = Text(row, "GameFontHighlightSmall", "")
        row.standing:SetPoint("RIGHT", -4, 0)
        row.standing:SetJustifyH("RIGHT")
        row.check:SetScript("OnClick", function(self)
            if not row.id then return end
            if not ns.SetRepTracked(row.id, self:GetChecked() and true or false) then
                self:SetChecked(false)
                ns.Print("You can track " .. ns.MAX_REPS .. " reputations. Remove one first.")
            end
        end)
        rows[i] = row
    end
    local more = Text(page, "GameFontDisableSmall", "")
    more:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -4)
    ns.repOptionRows, ns.repTrackedRows, ns.repList = rows, tracked, list

    local function FillList()
        local factions = ns.factionList or {}
        local total = #factions
        list.offset = math.max(0, math.min(list.offset, total - REP_ROWS))
        local full = #ns.TrackedReps() >= ns.MAX_REPS
        for i, row in ipairs(rows) do
            local f = factions[list.offset + i]
            row:SetShown(f ~= nil)
            row.id = false
            if f then
                if f.isHeader and not f.hasRep then
                    row.check:Hide()
                    row.name:ClearAllPoints()
                    row.name:SetPoint("LEFT", 2, 0)
                    row.name:SetText("|cffffd100" .. f.name .. "|r")
                    row.standing:SetText("")
                else
                    row.id = f.id
                    row.check:Show()
                    row.name:ClearAllPoints()
                    row.name:SetPoint("LEFT", row.check, "RIGHT", 4, 0)
                    local on = ns.IsRepTracked(f.id)
                    row.check:SetChecked(on)
                    if full and not on then row.check:Disable() else row.check:Enable() end
                    row.name:SetText(((full and not on) and "|cff888888" or "") .. f.name .. ((full and not on) and "|r" or ""))
                    local c = ns.StandingColor(f.reaction)
                    local _, _, pct, maxed = ns.RepProgress(f)
                    row.standing:SetText((ns.ColorCode(c) .. ns.StandingLabel(f.reaction) .. (maxed and "" or string.format(" %d%%", math.floor(pct))) .. "|r"))
                end
            end
        end
        if total == 0 then
            more:SetText("No reputations yet.")
        elseif total > REP_ROWS then
            more:SetText("Scroll for more (" .. (list.offset + 1) .. "-" .. math.min(total, list.offset + REP_ROWS) .. " of " .. total .. ").")
        else
            more:SetText("")
        end
    end
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(self, delta)
        self.offset = self.offset - delta * 3
        FillList()
    end)

    refreshers[#refreshers + 1] = function()
        for _, it in ipairs(items) do it.Refresh() end
        local reps = ns.TrackedReps()
        count:SetText("(" .. #reps .. "/" .. ns.MAX_REPS .. ")")
        for i, row in ipairs(tracked) do
            local id = reps[i]
            row.id = id or false
            local f = id and ns.FactionByID(id)
            if id then
                local name = f and f.name or ("Faction " .. id)
                local st = f and (" |cff999999" .. ns.StandingLabel(f.reaction) .. "|r") or ""
                row.name:SetText(i .. ". " .. name .. st)
            else
                row.name:SetText("|cff666666" .. i .. ". Empty slot|r")
            end
            row.up:SetShown(id ~= nil and i > 1)
            row.down:SetShown(id ~= nil and i < #reps)
            row.remove:SetShown(id ~= nil)
        end
        FillList()
    end
    -- Opening the tab reads every faction again (new ones, standings)
    page.fbpOnShow = function()
        if not InCombatLockdown() and ns.FullRepScan then ns.FullRepScan() end
        ns.RefreshOptions()
    end

    local note = NoNote(page)
    note:SetJustifyH("LEFT")
    note:SetPoint("BOTTOMLEFT", 16, 12)
end

---------------------------------------------------------------------------
-- Cooldowns > General: when to show, sound, typed-in IDs, IDs in tooltips
---------------------------------------------------------------------------
-- Cooldowns > Professions (1.8.3; was the right column of Utilities): the profession cooldown button's
-- switches, then a checkbox per profession cooldown this character has learned, with its time left
function ns.BuildProfessionExtras(parent)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(780, 400)
    local items = {}
    local h4 = Text(box, "GameFontNormalLarge", "Profession cooldowns")
    h4:SetPoint("TOPLEFT", 0, 0)
    local cb1 = MakeCheck(box, "Show a button when one is ready", function() return ns.db.utilities.cdButton end,
        function(v) ns.db.utilities.cdButton = v; ns.UpdateTradeCooldowns(); ns.UpdateMovers() end)
    cb1:SetPoint("TOPLEFT", h4, "BOTTOMLEFT", -4, -6)
    local cb2 = MakeCheck(box, "Pulsing glow on the button", function() return ns.db.utilities.cdButtonGlow end,
        function(v) ns.db.utilities.cdButtonGlow = v; ns.UpdateTradeCooldowns() end)
    cb2:SetPoint("LEFT", cb1.labelText, "RIGHT", 30, 0)
    items[#items + 1] = cb1; items[#items + 1] = cb2
    ns.tradeButtonCheck, ns.tradeGlowCheck = cb1, cb2
    local sub = NoNote(box)
    sub:SetPoint("TOPLEFT", cb1, "BOTTOMLEFT", 4, -6)
    local none = Text(box, "GameFontDisable", "None learned on this character.")
    none:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -10)

    local rows = {}
    function box.Refresh()
        for _, it in ipairs(items) do it.Refresh() end
        local n = 0
        for _, entry in ipairs(ns.TRADE_CDS) do
            if ns.IsTradeCDLearned(entry) then
                n = n + 1
                local row = rows[n]
                if not row then
                    row = CreateFrame("Frame", nil, box)
                    row:SetSize(340, 26)
                    row:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", -4, -6 - (n - 1) * 26)
                    row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
                    row.check:SetSize(24, 24)
                    row.check:SetPoint("LEFT")
                    row.icon = row:CreateTexture(nil, "ARTWORK")
                    row.icon:SetSize(18, 18)
                    row.icon:SetPoint("LEFT", row.check, "RIGHT", 2, 0)
                    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                    row.name = Text(row, "GameFontHighlight")
                    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
                    row.name:SetWidth(210)
                    row.name:SetJustifyH("LEFT")
                    row.name:SetWordWrap(false)
                    row.status = Text(row, "GameFontHighlightSmall")
                    row.status:SetPoint("RIGHT", row, "RIGHT", 0, 0)
                    rows[n] = row
                end
                row.icon:SetTexture(ns.TradeCDIcon(entry) or 134400)
                row.name:SetText(ns.TradeCDName(entry))
                local left = ns.TradeCDRemaining(entry)
                row.status:SetText(left <= 0 and "|cff55ff55Ready|r" or ("|cffffd100" .. ns.FormatDuration(left) .. "|r"))
                row.check:SetChecked(ns.IsTradeCDTracked(entry.key))
                row.check:SetScript("OnClick", function(self) ns.SetTradeCDTracked(entry.key, self:GetChecked()) end)
                row:Show()
            end
        end
        for i = n + 1, #rows do rows[i]:Hide() end
        none:SetShown(n == 0)
        ns.tradeCDRows = rows
        if ns.SkinNewOptionWidgets then ns.SkinNewOptionWidgets() end
    end
    return box
end

function ns.BuildCooldownGeneralExtras(parent)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(780, 460)
    local items = {}
    local function O() return ns.db.cooldowns end
    local function Check(label, get, set)
        local c = MakeCheck(box, label, get, set)
        items[#items + 1] = c
        return c
    end
    local h1 = Text(box, "GameFontNormalLarge", "When to show a cooldown")
    h1:SetPoint("TOPLEFT", 0, 0)
    local modes = {
        { "soon", "When it's ready, and 10 seconds before (with a timer)" },
        { "ready", "Only when it's ready (hidden while on cooldown)" },
        { "always", "Always (greyed out with a timer while on cooldown)" },
    }
    local prev, modeChecks = h1, {}
    for i, m in ipairs(modes) do
        local c = Check(m[2], function() return O().mode == m[1] end, function()
            O().mode = m[1]; ns.UpdateCooldowns(); ns.RefreshOptions()
        end)
        c:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", i == 1 and -4 or 0, i == 1 and -6 or -2)
        modeChecks[m[1]] = c
        prev = c
    end
    ns.cooldownModeChecks = modeChecks

    local snd = Check("Play a sound when one is ready", function() return O().sound end, function(v) O().sound = v end)
    snd:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -12)
    local function Choice()
        for _, e in ipairs(ns.SOUNDS or {}) do if e.key == O().soundKey then return e end end
        return ns.SOUNDS and ns.SOUNDS[1]
    end
    local picker = MakeSoundPicker(box, items, function() return ns.SOUNDS or {} end,
        function() local c = Choice(); return c and c.key end,
        function(key) O().soundKey = key; ns.PlayCooldownSound() end,
        function() local c = Choice(); return c and c.label or "" end)
    picker:SetPoint("LEFT", snd.labelText, "RIGHT", 10, 0)
    ns.cooldownSoundPicker = picker
    local play = MakeButton(box, "Play", 50, function() ns.PlayCooldownSound() end)
    play:SetPoint("LEFT", picker, "RIGHT", 6, 0)

    local ids = Check("Show spell and item IDs in tooltips", function() return O().tooltipIDs end, function(v) O().tooltipIDs = v end)
    ids:SetPoint("TOPLEFT", snd, "BOTTOMLEFT", 0, -2)
    ns.tooltipIDsCheck = ids
    local trk = Check("Track my equipped on-use trinkets", function() return O().trinkets end,
        function(v) O().trinkets = v; ns.UpdateCooldowns() end)
    trk:SetPoint("TOPLEFT", ids, "BOTTOMLEFT", 0, -2)
    HoverTip(trk, "The trinkets you're wearing that have a Use effect, without typing their IDs. Follows you when you swap them.")
    ns.cooldownTrinketsCheck = trk
    local clk = Check("Click an icon to cast the spell or use the item", function() return O().click end,
        function(v) O().click = v; ns.UpdateCooldowns() end)
    clk:SetPoint("TOPLEFT", trk, "BOTTOMLEFT", 0, -2)
    HoverTip(clk, "In combat the icons keep their places (waiting ones fade out) because clickable buttons can't move during combat.")
    ns.cooldownClickCheck = clk

    -- Track any spell or item by its ID
    local h2 = Text(box, "GameFontNormalLarge", "Track a spell or item by ID")
    h2:SetPoint("TOPLEFT", clk, "BOTTOMLEFT", 4, -18)
    local idBox = CreateFrame("EditBox", nil, box, "InputBoxTemplate")
    idBox:SetSize(100, 22)
    idBox:SetAutoFocus(false)
    idBox:SetNumeric(true)
    idBox:SetMaxLetters(9)
    idBox:SetPoint("TOPLEFT", h2, "BOTTOMLEFT", 6, -8)
    local status = Text(box, "GameFontHighlightSmall", "")
    local function Add(kind)
        local ok, err = ns.AddCustomCooldown(kind, idBox:GetText())
        if ok then idBox:SetText(""); status:SetText("") else status:SetText("|cffff6060" .. err .. "|r") end
        idBox:ClearFocus()
        ns.RefreshOptions()
    end
    local addSpell = MakeButton(box, "Add spell", 90, function() Add("spell") end)
    addSpell:SetPoint("LEFT", idBox, "RIGHT", 8, 0)
    local addItem = MakeButton(box, "Add item", 90, function() Add("item") end)
    addItem:SetPoint("LEFT", addSpell, "RIGHT", 6, 0)
    status:SetPoint("LEFT", addItem, "RIGHT", 10, 0)
    idBox:SetScript("OnEnterPressed", function() Add("spell") end)
    idBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    ns.cooldownIDBox, ns.cooldownAddSpell, ns.cooldownAddItem, ns.cooldownIDStatus = idBox, addSpell, addItem, status

    local rows = {}
    for i = 1, 8 do
        local r = CreateFrame("Frame", nil, box)
        r:SetSize(370, 24)
        -- two columns of 4 (1.8.3: the second row of sub-tabs left no room for 8 in one column)
        r:SetPoint("TOPLEFT", idBox, "BOTTOMLEFT", -6 + (i > 4 and 390 or 0), -10 - ((i - 1) % 4) * 26)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(22, 22)
        r.icon:SetPoint("LEFT")
        r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        r.name = Text(r, "GameFontHighlight", "")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.remove = MakeButton(r, "Remove", 70, function() if r.index then ns.RemoveCustomCooldown(r.index); ns.RefreshOptions() end end)
        r.remove:SetPoint("RIGHT")
        rows[i] = r
    end
    ns.cooldownCustomRows = rows
    items[#items + 1] = { Refresh = function()
        local list = ns.db.cooldowns.custom
        for i, r in ipairs(rows) do
            local c = list[i]
            r.index = c and i or false
            r:SetShown(c ~= nil)
            if c then
                local name, icon
                if c.kind == "item" then name, icon = C_Item.GetItemNameByID(c.id), C_Item.GetItemIconByID(c.id)
                else name, icon = ns.SpellName(c.id), ns.SpellTexture(c.id) end
                r.icon:SetTexture(icon or 134400)
                r.name:SetText((name or "?") .. "  |cff999999(" .. c.kind .. " " .. c.id .. ")|r")
            end
        end
        local full = #list >= #rows
        if full then addSpell:Disable(); addItem:Disable() else addSpell:Enable(); addItem:Enable() end
    end }

    box.Refresh = function() for _, it in ipairs(items) do it.Refresh() end end
    return box
end

---------------------------------------------------------------------------
-- Dungeons page: dungeon item counters (RunCounters.lua), one checkbox per ns.RUN_COUNTERS row
---------------------------------------------------------------------------
local function BuildDungeons(page)
    local items = {}
    local h1 = Text(page, "GameFontNormalLarge", "Dungeon item counters")
    h1:SetPoint("TOPLEFT", 16, -12)
    -- One title per dungeon, its items underneath; two columns (the first half of the dungeons left)
    local dungeons, byName = {}, {}
    for _, rc in ipairs(ns.RUN_COUNTERS or {}) do
        local d = rc.dungeon or (rc.instances and rc.instances[1]) or "?"
        if not byName[d] then byName[d] = {}; dungeons[#dungeons + 1] = d end
        table.insert(byName[d], rc)
    end
    local rows, titles = {}, {}
    local half = math.ceil(#dungeons / 2)
    local colY = { -40, -40 }
    for di, d in ipairs(dungeons) do
        local col = di <= half and 1 or 2
        local x = col == 1 and 16 or 410
        local t = Text(page, "GameFontNormal", d)
        t:SetPoint("TOPLEFT", page, "TOPLEFT", x, colY[col])
        titles[#titles + 1] = t
        colY[col] = colY[col] - 20
        for _, rc in ipairs(byName[d]) do
            local label = rc.label .. (rc.target and (" (" .. rc.target .. ")") or "")
            local cc = MakeCheck(page, label, function() return ns.RunCounterEnabled(rc) end,
                function(v) ns.db.runCounters[rc.key] = v; ns.UpdateRunCounter(); ns.UpdateMovers() end)
            cc:SetPoint("TOPLEFT", page, "TOPLEFT", x - 4, colY[col])
            -- the item's icon, between the checkbox and its name (on the page: never on the checkbox)
            local icon = page:CreateTexture(nil, "ARTWORK")
            icon.fbpOwn = true
            icon:SetSize(20, 20)
            icon:SetPoint("LEFT", cc, "RIGHT", 2, 0)
            icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            icon:SetTexture(C_Item.GetItemIconByID(rc.items[1]) or 134400)
            cc.labelText:ClearAllPoints()
            cc.labelText:SetPoint("LEFT", icon, "RIGHT", 6, 0)
            HoverTip(cc, "Counts " .. rc.label .. " looted by anyone in your group this run. Shown only inside "
                .. d .. "; a new run starts from 0.")
            cc.fbpIcon, cc.fbpCounter = icon, rc
            items[#items + 1] = cc
            rows[#rows + 1] = cc
            colY[col] = colY[col] - 26
        end
        colY[col] = colY[col] - 10
    end
    ns.counterOptionRows, ns.counterOptionTitles = rows, titles
    refreshers[#refreshers + 1] = function()
        for _, it in ipairs(items) do
            it.Refresh()
            local icon = C_Item.GetItemIconByID(it.fbpCounter.items[1]) -- icons can arrive later
            if icon then it.fbpIcon:SetTexture(icon) end
        end
    end
end

---------------------------------------------------------------------------
-- Supplies page (pages.reagents): counters (with ammo, soul shards, poison supply) and restocking
---------------------------------------------------------------------------
local selectedReagentClass

local function BuildReagents(page)
    local items = {}
    local R = function() return ns.db.reagents end
    local h1 = Text(page, "GameFontNormalLarge", "Supplies")
    h1:SetPoint("TOPLEFT", 16, -12)
    local sub = NoNote(page)
    sub:SetPoint("TOPLEFT", h1, "BOTTOMLEFT", 0, -4)

    local c1 = MakeCheck(page, "Show supply counters", function() return R().enabled end,
        function(v) R().enabled = v; ns.UpdateMovers(); ns.RequestBuffUpdate() end)
    c1:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", -4, -6)
    local c2 = MakeCheck(page, "Always show counts (not only when low)", function() return R().alwaysShow end,
        function(v) R().alwaysShow = v; ns.RequestBuffUpdate() end)
    c2:SetPoint("TOPLEFT", c1, "TOPLEFT", 300, 0)
    local c3 = MakeCheck(page, "Keep them visible in combat", function() return R().inCombat end,
        function(v) R().inCombat = v; ns.RequestBuffUpdate() end)
    c3:SetPoint("TOPLEFT", c1, "BOTTOMLEFT", 0, -2)
    local c4 = MakeCheck(page, "Restock reagents at vendors", function() return R().restock end,
        function(v) R().restock = v end)
    c4:SetPoint("TOPLEFT", c3, "TOPLEFT", 300, 0)
    local spend = MakeSlider(page, "Never spend more than (gold per visit)", 1, 100, 1,
        function() return R().maxSpend end, function(v) R().maxSpend = v end)
    spend:SetPoint("TOPLEFT", c4, "BOTTOMLEFT", 8, -22)
    local spendNote = NoNote(page)
    spendNote:SetPoint("TOPLEFT", c3, "BOTTOMLEFT", 4, -8)
    spendNote:SetJustifyH("LEFT")
    for _, it in ipairs({ c1, c2, c3, c4, spend }) do items[#items + 1] = it end
    ns.reagentChecks = { enabled = c1, always = c2, inCombat = c3, restock = c4, spend = spend }

    -- Sub-tabs: General (ammo), Items (tracked by ID, 1.8.2), then each class that has supplies of its
    -- own (1.8.3: no Warrior or Hunter tab; a Hunter's ammo is on General)
    local panels, tabBtns = {}, {}
    local function HasSupplies(class)
        return class == "WARLOCK" or class == "ROGUE" or #(ns.REAGENTS[class] or {}) > 0
    end
    local order = { "GENERAL", "ITEMS" }
    for _, c in ipairs(ns.CLASS_ORDER) do if HasSupplies(c) then order[#order + 1] = c end end
    local function ShowClass(class)
        selectedReagentClass = class
        for c, p in pairs(panels) do p:SetShown(c == class) end
        for c, b in pairs(tabBtns) do if c == class then b:LockHighlight() else b:UnlockHighlight() end end
    end
    for i, class in ipairs(order) do
        local b = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
        b:SetSize(60, 22)
        b:SetText(ClassLabel(class))
        local fs = b:GetFontString()
        if fs then fs:SetFontObject("GameFontHighlightSmall") end
        -- Two rows (1.8.3): General and Items on top, the classes below
        local topRow = class == "GENERAL" or class == "ITEMS"
        local col = topRow and (i - 1) or (i - 3)
        b:SetPoint("TOPLEFT", 10 + col * 62, topRow and -150 or -174)
        b:SetScript("OnClick", function() ShowClass(class) end)
        tabBtns[class] = b
        local panel = CreateFrame("Frame", nil, page)
        panel:SetPoint("TOPLEFT", 12, -206)
        panel:SetPoint("BOTTOMRIGHT", -12, 30)
        panel:Hide()
        panel.fbpShow = function() ShowClass(class) end
        panel.fbpName = ClassLabel(class)
        panels[class] = panel
    end
    ns.reagentPanels = panels
    ns.reagentTabs = tabBtns

    -- One counter row: checkbox, icon, name, note, then sliders
    local function CounterRow(panel, y, icon, label, note, getOn, setOn, sliders)
        local c = MakeCheck(panel, label, getOn, function(v) setOn(v); ns.RequestBuffUpdate() end)
        c:SetPoint("TOPLEFT", 0, y)
        c.icon = c:GetParent():CreateTexture(nil, "ARTWORK") -- on the panel: menu skins strip a checkbox's own textures
        rawset(c.icon, "fbpOwn", true)
        c.icon:SetSize(20, 20)
        c.icon:SetPoint("LEFT", c, "RIGHT", 2, 0)
        c.icon:SetTexture(icon or 134400)
        c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        c.labelText:ClearAllPoints()
        c.labelText:SetPoint("LEFT", c.icon, "RIGHT", 6, 0)
        HoverTip(c, note)
        items[#items + 1] = c
        local x = 52 -- sliders line up with the name, not the checkbox
        for _, sdef in ipairs(sliders) do
            local s = MakeSlider(panel, sdef[1], sdef[2], sdef[3], sdef[4], sdef[5],
                function(v) sdef[6](v); ns.RequestBuffUpdate() end)
            s:SetPoint("TOPLEFT", c, "BOTTOMLEFT", x, -18)
            if s.SetWidth then s:SetWidth(200) end
            items[#items + 1] = s
            x = x + 250
        end
        return c
    end

    -- General: ammo
    CounterRow(panels.GENERAL, 0, 132382, "Ammo", "Bows, guns and crossbows; shows \"No Ammo\" when none is equipped",
        function() return ns.db.ammoEnabled end, function(v) ns.db.ammoEnabled = v end,
        { { "Warn below this many", 0, 2000, 50, function() return ns.db.ammoThreshold end, function(v) ns.db.ammoThreshold = v end } })
    local D = function() return ns.db.durability end
    local dur = CounterRow(panels.GENERAL, -64, ns.REPAIR_ICON, "Durability", "Your most worn equipped item, in %",
        function() return D().enabled end, function(v) D().enabled = v end,
        { { "Show below this % (any item)", 5, 100, 5, function() return D().threshold end, function(v) D().threshold = v end } })
    local d1 = MakeCheck(panels.GENERAL, "Warn me when I enter a dungeon or raid below it", function() return D().instanceWarn end,
        function(v) D().instanceWarn = v end)
    d1:SetPoint("TOPLEFT", dur, "BOTTOMLEFT", 26, -50) -- under the Durability icon: they belong to it
    local d2 = MakeCheck(panels.GENERAL, "Warn me when my party fills up to 5 below it", function() return D().partyWarn end,
        function(v) D().partyWarn = v end)
    d2:SetPoint("TOPLEFT", d1, "BOTTOMLEFT", 0, -2)
    local d3 = MakeCheck(panels.GENERAL, "Repair everything at vendors who can repair (uses your gold)", function() return D().autoRepair end,
        function(v) D().autoRepair = v end)
    d3:SetPoint("TOPLEFT", d2, "BOTTOMLEFT", 0, -2)
    items[#items + 1] = d1; items[#items + 1] = d2; items[#items + 1] = d3
    ns.durabilityChecks = { instance = d1, party = d2, repair = d3 }

    -- Items: any item tracked by its ID (Packets of Tharlendris Seeds, Un'Goro Soil...), any class
    do
        local panel = panels.ITEMS
        local h2 = Text(panel, "GameFontNormalLarge", "Track an item by ID")
        h2:SetPoint("TOPLEFT", 4, 0)
        local idLabel = Text(panel, "GameFontHighlight", "Item ID:")
        idLabel:SetPoint("TOPLEFT", h2, "BOTTOMLEFT", 0, -12)
        local idBox = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
        idBox:SetSize(100, 22)
        idBox:SetAutoFocus(false)
        idBox:SetNumeric(true)
        idBox:SetMaxLetters(9)
        idBox:SetPoint("LEFT", idLabel, "RIGHT", 12, 0)
        local status = Text(panel, "GameFontHighlightSmall", "")
        local function Add()
            local ok, err = ns.AddCustomSupply(idBox:GetText())
            if ok then idBox:SetText(""); status:SetText("") else status:SetText("|cffff6060" .. err .. "|r") end
            idBox:ClearFocus()
            ns.RefreshOptions()
        end
        local add = MakeButton(panel, "Add item", 90, Add)
        add:SetPoint("LEFT", idBox, "RIGHT", 8, 0)
        HoverTip(add, "Shows the item's count with your supplies when you carry fewer than \"Warn below\". "
            .. "With restocking on, vendors who sell it top it up to \"Keep\" (0 = never buy it).")
        status:SetPoint("LEFT", add, "RIGHT", 10, 0)
        idBox:SetScript("OnEnterPressed", Add)
        idBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        ns.supplyIDBox, ns.supplyAddButton, ns.supplyIDStatus = idBox, add, status

        -- One row per tracked item: icon, name and ID, Warn below, Keep, Remove.
        -- Built once; their sliders stay out of Search (6 copies of the same names would only crowd it).
        local before = #searchables
        local rows = {}
        local function Entry(r) return r.index and ns.CustomSupplies()[r.index] end
        for i = 1, ns.MAX_CUSTOM_SUPPLIES do
            local r = CreateFrame("Frame", nil, panel)
            r:SetSize(760, 44)
            r:SetPoint("TOPLEFT", idLabel, "BOTTOMLEFT", 0, -26 - (i - 1) * 48)
            r.icon = r:CreateTexture(nil, "ARTWORK")
            rawset(r.icon, "fbpOwn", true)
            r.icon:SetSize(24, 24)
            r.icon:SetPoint("LEFT", 0, -4)
            r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            r.name = Text(r, "GameFontHighlight", "")
            r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
            r.name:SetWidth(200)
            r.name:SetJustifyH("LEFT")
            r.warn = MakeSlider(r, "Warn below this many", 0, 200, 1,
                function() local c = Entry(r); return c and c.warn or 0 end,
                function(v) local c = Entry(r); if c then c.warn = v; ns.RequestBuffUpdate() end end)
            r.warn:SetPoint("LEFT", r.icon, "RIGHT", 240, 0)
            r.warn:SetWidth(150)
            r.keep = MakeSlider(r, "Keep (when restocking)", 0, 200, 1,
                function() local c = Entry(r); return c and c.keep or 0 end,
                function(v) local c = Entry(r); if c then c.keep = v end end)
            r.keep:SetPoint("LEFT", r.warn, "RIGHT", 50, 0)
            r.keep:SetWidth(150)
            r.remove = MakeButton(r, "Remove", 70, function()
                if r.index then ns.RemoveCustomSupply(r.index); ns.RefreshOptions() end
            end)
            r.remove:SetPoint("LEFT", r.keep, "RIGHT", 50, 0)
            rows[i] = r
        end
        for j = #searchables, before + 1, -1 do searchables[j] = nil end
        local empty = Text(panel, "GameFontDisableSmall", "Nothing to track")
        empty:SetPoint("TOPLEFT", idLabel, "BOTTOMLEFT", 0, -20)
        ns.supplyRows, ns.supplyEmpty = rows, empty
        local function RefreshRows()
            local list = ns.CustomSupplies()
            for i, r in ipairs(rows) do
                local c = list[i]
                r.index = c and i or false
                r:SetShown(c ~= nil)
                if c then
                    r.icon:SetTexture(C_Item.GetItemIconByID(c.id) or 134400)
                    r.name:SetText(ns.CustomSupplyName(c.id) .. "  |cff999999(" .. c.id .. ")|r")
                    r.warn.Refresh(); r.keep.Refresh()
                end
            end
            empty:SetShown(#list == 0)
            if #list >= ns.MAX_CUSTOM_SUPPLIES then add:Disable() else add:Enable() end
        end
        items[#items + 1] = { Refresh = RefreshRows }
        panel:HookScript("OnShow", RefreshRows) -- item names that arrived since
    end

    for _, class in ipairs(ns.CLASS_ORDER) do
      local panel, y = panels[class], 0
      if panel then
        if class == "WARLOCK" then
            CounterRow(panel, y, C_Item.GetItemIconByID(ns.SOUL_SHARD_ITEM) or 134075, "Soul Shards", "",
                function() return ns.db.shardsEnabled end, function(v) ns.db.shardsEnabled = v end,
                { { "Warn below this many", 1, 30, 1, function() return ns.db.shardThreshold end, function(v) ns.db.shardThreshold = v end } })
            y = y - 64
        elseif class == "ROGUE" then
            CounterRow(panel, y, 132273, "Poison supply", "Each selected poison type, all ranks",
                function() return ns.db.poisonSupplyEnabled end, function(v) ns.db.poisonSupplyEnabled = v end,
                { { "Warn below this many", 1, 40, 1, function() return ns.db.poisonThreshold end, function(v) ns.db.poisonThreshold = v end } })
            y = y - 64
        end
        for _, e in ipairs(ns.REAGENTS[class] or {}) do
            local icon = C_Item.GetItemIconByID(e.choices[1].item)
            CounterRow(panel, y, icon, e.label, e.note,
                function() return ns.IsReagentEnabled(e.key) end, function(v) ns.SetReagentEnabled(e.key, v) end,
                { { "Warn below this many", 0, 100, 1, function() return ns.ReagentWarn(e) end, function(v) ns.db.reagents.warn[e.key] = v end },
                  { "Keep (when restocking)", 0, 200, 1, function() return ns.ReagentKeep(e) end, function(v) ns.db.reagents.keep[e.key] = v end } })
            y = y - 64
        end
      end
    end

    refreshers[#refreshers + 1] = function() for _, it in ipairs(items) do it.Refresh() end end
    local note = NoNote(page)
    note:SetPoint("BOTTOMLEFT", 16, 12)
    local start = selectedReagentClass or ns.playerClass
    ShowClass(panels[start] and start or "GENERAL")
end

-- General > "Warnings and sounds": warnings before buffs run out (every reminder that has a timer)
function ns.BuildWarningsSection(parent)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(660, 190)
    local items = {}
    -- Warnings before buffs run out (every class; covers party buffs, food and Well Rested too)
    local hw = Text(box, "GameFontNormalLarge", "Buff Expiration")
    hw:SetPoint("TOPLEFT", 0, 0)
    local w0 = MakeCheck(box, "Warn before buffs run out", function() return ns.db.warn.enabled end,
        function(v) ns.db.warn.enabled = v; ns.RequestBuffUpdate() end)
    w0:SetPoint("TOPLEFT", hw, "BOTTOMLEFT", -4, -6)
    items[#items + 1] = w0
    ns.warnCheck = w0
    local wsNote = NoNote(box)
    local function Examples()
        local p = ns.db.warn.percent
        if p <= 0 then wsNote:SetText("|cff888888Off|r") return end
        local function at(mins) return ns.FormatLeft(math.max(mins * 60 * p / 100, ns.WARN_MIN_SECONDS)) end
        wsNote:SetText(("|cff888888Fortitude (30 min): %s left\nBlessing (5 min): %s left\nGreater Blessing (15 min): %s left|r")
            :format(at(30), at(5), at(15)))
    end
    local ws = MakeSlider(box, "Warn when this much time is left (%)", 0, 25, 1,
        function() return ns.db.warn.percent end,
        function(v) ns.db.warn.percent = v; Examples(); ns.RequestBuffUpdate() end)
    ws:SetPoint("TOPLEFT", w0, "BOTTOMLEFT", 8, -22)
    items[#items + 1] = ws
    items[#items + 1] = { Refresh = Examples }
    ns.warnSlider = ws
    ns.warnExamples = wsNote
    wsNote:SetPoint("LEFT", ws, "RIGHT", 50, 0) -- examples beside the slider
    wsNote:SetJustifyH("LEFT")
    local wc1 = MakeCheck(box, "Play a sound when a warning appears", function() return ns.db.warn.sound end,
        function(v) ns.db.warn.sound = v end)
    wc1:SetPoint("TOPLEFT", ws, "BOTTOMLEFT", -8, -20)
    -- Which sound: a dropdown of ns.WARN_SOUNDS (Data.lua) and a Play button for the chosen one
    local soundDD = MakeSoundPicker(box, items, ns.AllWarnSounds,
        function() local c = ns.WarnSoundChoice(); return c and c.key end,
        function(key) ns.SetWarnSound(key) end,
        function() local c = ns.WarnSoundChoice(); return c and c.label or "" end)
    soundDD:SetPoint("LEFT", wc1.labelText, "RIGHT", 10, 0)
    ns.warnSoundPicker = soundDD
    local play = MakeButton(box, "Play", 50, function() ns.PlayWarnSound() end)
    play:SetPoint("LEFT", soundDD, "RIGHT", 6, 0)
    ns.warnSoundPlay = play
    local wc2 = MakeCheck(box, "Only in dungeons, raids and battlegrounds", function() return ns.db.warn.instancesOnly end,
        function(v) ns.db.warn.instancesOnly = v; ns.RequestBuffUpdate() end)
    wc2:SetPoint("TOPLEFT", wc1, "BOTTOMLEFT", 0, -2)
    items[#items + 1] = wc1; items[#items + 1] = wc2
    local wNote = NoNote(box)
    wNote:SetJustifyH("LEFT")
    wNote:SetPoint("TOPLEFT", wc2, "BOTTOMLEFT", 4, -6)
    wNote:SetWidth(640)
    Examples()

    box.Refresh = function() for _, it in ipairs(items) do it.Refresh() end end
    refreshers[#refreshers + 1] = box.Refresh
    return box
end

-- Buffs > Racials: Skyborne ley lines and convergences
function ns.BuildSkyborneExtras(parent)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(600, 200)
    local items = {}
    -- Skyborne racials
    local hs = Text(box, "GameFontNormalLarge", "Skyborne racials")
    hs:SetPoint("TOPLEFT", 0, 0)
    -- 1.8.4: one reminder while Attuned / Charged is missing; the top-up slider and the at-the-spot
    -- check were removed (the addon can't tell where ley lines and convergences are)
    local s0 = MakeCheck(box, "Remind me when Attuned or Charged is missing", function() return ns.db.skyborne.enabled end,
        function(v) ns.db.skyborne.enabled = v; ns.RequestBuffUpdate() end)
    s0:SetPoint("TOPLEFT", hs, "BOTTOMLEFT", -4, -6)
    HoverTip(s0, "An icon in the buff row while the 1-hour buff is gone. Click it once you're on a leyline "
        .. "(Read Leyline) or an elemental convergence (Skysight).")
    local s1 = MakeCheck(box, "Play a sound when it runs out", function() return ns.db.skyborne.sound end,
        function(v) ns.db.skyborne.sound = v end)
    s1:SetPoint("TOPLEFT", s0, "BOTTOMLEFT", 0, -4)
    items[#items + 1] = s0; items[#items + 1] = s1
    -- Which sound (1.8.3): the shared list, like Buff Expiration
    local picker = MakeSoundPicker(box, items, function() return ns.AllWarnSounds() end,
        function() local c = ns.SkyborneSoundChoice(); return c and c.key end,
        function(key) ns.db.skyborne.soundKey = key; ns.PlaySoundEntry(ns.SkyborneSoundChoice()) end,
        function() local c = ns.SkyborneSoundChoice(); return c and c.label or "" end)
    picker:SetPoint("LEFT", s1.labelText, "RIGHT", 10, 0)
    local play = MakeButton(box, "Play", 50, function() ns.PlaySoundEntry(ns.SkyborneSoundChoice()) end)
    play:SetPoint("LEFT", picker, "RIGHT", 6, 0)
    ns.skyborneChecks = { enabled = s0, sound = s1, picker = picker, play = play }
    local note = NoNote(box)
    note:SetJustifyH("LEFT")
    note:SetPoint("TOPLEFT", ss, "BOTTOMLEFT", -4, -30)
    box.Refresh = function() for _, it in ipairs(items) do it.Refresh() end end
    box:Hide()
    return box
end

-- Buffs > General: reminders for every class
function ns.BuildGeneralBuffExtras(parent)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(660, 400)
    local items = {}
    local function Row(anchor, y, icon, label, get, set)
        local c = MakeCheck(box, label, get, function(v) set(v); ns.RequestBuffUpdate() end)
        if anchor then c:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, y) else c:SetPoint("TOPLEFT", 0, y) end
        c.icon = c:GetParent():CreateTexture(nil, "ARTWORK") -- on the panel: menu skins strip a checkbox's own textures
        rawset(c.icon, "fbpOwn", true)
        c.icon:SetSize(22, 22)
        c.icon:SetPoint("LEFT", c, "RIGHT", 4, 0)
        c.icon:SetTexture(icon)
        c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        c.labelText:ClearAllPoints()
        c.labelText:SetPoint("LEFT", c.icon, "RIGHT", 8, 0)
        items[#items + 1] = c
        return c
    end
    local h = Text(box, "GameFontNormalLarge", "All classes")
    h:SetPoint("TOPLEFT", 0, 0)
    local herbIcon = ns.SpellTexture(ns.GATHER_TRACKING[1]) or 133939
    local tracking = Row(nil, -26, herbIcon, "Find Herbs / Find Minerals is off",
        function() return ns.db.general.gatherTracking end, function(v) ns.db.general.gatherTracking = v end)
    local trackNote = NoNote(box)
    trackNote:SetPoint("TOPLEFT", tracking, "BOTTOMLEFT", 30, 0)
    -- (The food reminder moved to Consumables > Food in 1.8.3.)
    local rested = Row(tracking, -14, ns.RESTED_REMINDER_ICON, "Missing sleeping bag buff (Well Rested)",
        function() return ns.db.general.rested end, function(v) ns.db.general.rested = v end)
    local hideMax = MakeCheck(box, "Don't remind me at max level", function() return ns.db.general.restedHideMax end,
        function(v) ns.db.general.restedHideMax = v; ns.RequestBuffUpdate() end)
    hideMax:SetPoint("TOPLEFT", rested, "BOTTOMLEFT", 30, -2)
    items[#items + 1] = hideMax
    -- Beside the checkbox rather than on its own line (this sub-tab is full)
    local tip = NoNote(box)
    tip:SetPoint("LEFT", hideMax.labelText, "RIGHT", 8, 0)

    -- Miscellaneous: buffs from an item (ns.MISC_ITEMS), only while it's in your bags
    local mh = Text(box, "GameFontNormalLarge", "Miscellaneous")
    mh:SetPoint("TOPLEFT", hideMax, "BOTTOMLEFT", -30, -14)
    local prev, miscRows = mh, {}
    for i, e in ipairs(ns.MISC_ITEMS or {}) do
        local r = Row(prev, i == 1 and -6 or -2, C_Item.GetItemIconByID(e.items[1]) or ns.MISC_ICON, e.label,
            function() return ns.MiscEnabled(e) end, function(v) ns.db.misc[e.key] = v end)
        if e.note then HoverTip(r, e.note) end
        r.miscEntry = e
        miscRows[#miscRows + 1] = r
        prev = r
    end
    ns.miscOptionRows = miscRows

    -- Buff Expiration (warnings), under the all-class and miscellaneous reminders
    local warn = ns.BuildWarningsSection(box)
    warn:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -16)
    items[#items + 1] = warn

    box.Refresh = function()
        for _, it in ipairs(items) do it.Refresh() end
        for _, r in ipairs(miscRows) do -- item icons can arrive after the window was built
            local icon = C_Item.GetItemIconByID(r.miscEntry.items[1])
            if icon then r.icon:SetTexture(icon) end
        end
    end
    box:Hide()
    return box
end

-- Rogue section: one poison per weapon, plus the low-supply reminder
function ns.BuildRogueExtras(parent)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(600, 330)
    local items = {}

    local h = Text(box, "GameFontNormalLarge", "Poisons")
    h:SetPoint("TOPLEFT", 0, 0)
    local sub = NoNote(box)
    sub:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -4)

    local choices = {}
    for _, key in ipairs(ns.POISON_ORDER) do choices[#choices + 1] = key end
    choices[#choices + 1] = "none"

    local function PoisonName(key)
        if key == "none" then return "None" end
        local p = ns.POISONS[key]
        local name = C_Item.GetItemNameByID(p.items[1]) or p.label
        return (name:gsub("%s+[IVX]+$", ""))
    end

    for col, hand in ipairs({ "main", "off" }) do
        local title = Text(box, "GameFontNormal", hand == "main" and "Main Hand" or "Off Hand")
        title:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", (col - 1) * 260, -12)
        for i, key in ipairs(choices) do
            local c = MakeCheck(box, PoisonName(key),
                function() return ns.db.poisons[hand] == key end,
                function()
                    ns.db.poisons[hand] = key
                    box.Refresh()
                    ns.RequestBuffUpdate()
                end)
            c:SetPoint("TOPLEFT", title, "BOTTOMLEFT", -4, -4 - (i - 1) * 26)
            if key ~= "none" then
                c.icon = c:GetParent():CreateTexture(nil, "ARTWORK") -- on the panel: menu skins strip a checkbox's own textures
                rawset(c.icon, "fbpOwn", true)
                c.icon:SetSize(18, 18)
                c.icon:SetPoint("LEFT", c, "RIGHT", 2, 0)
                c.icon:SetTexture(C_Item.GetItemIconByID(ns.POISONS[key].items[1]) or 132273)
                c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                c.labelText:ClearAllPoints()
                c.labelText:SetPoint("LEFT", c.icon, "RIGHT", 4, 0)
            else
                c.labelText:ClearAllPoints() -- no icon: keep "None" in line with the poison names
                c.labelText:SetPoint("LEFT", c, "RIGHT", 24, 0)
            end
            items[#items + 1] = c
        end
    end

    local moved = NoNote(box)
    moved:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -200)

    box.Refresh = function()
        for _, it in ipairs(items) do it.Refresh() end
    end
    box:Hide()
    return box
end

-- Warlock section: soul shard reminder and the demon button settings
function ns.BuildWarlockExtras(parent)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(600, 330)
    local items = {}

    local h2 = Text(box, "GameFontNormalLarge", "Demon button")
    h2:SetPoint("TOPLEFT", 0, 0)
    local c2 = MakeCheck(box, "Show demon summon button", function() return ns.db.demon.enabled end,
        function(v) ns.db.demon.enabled = v; ns.RunOutOfCombat("demons", ns.LayoutDemons) end)
    c2:SetPoint("TOPLEFT", h2, "BOTTOMLEFT", -4, -4)
    local s2 = MakeSlider(box, "Button size", 20, 80, 1, function() return ns.db.demon.size end,
        function(v) ns.db.demon.size = v; ns.ApplyLayout() end)
    s2:SetPoint("LEFT", c2.labelText, "RIGHT", 30, -4)
    items[#items + 1] = c2; items[#items + 1] = s2

    -- Expansion: orientation + direction, each a pair of "radio" checkboxes
    local function Radio(label, get, set)
        local c = MakeCheck(box, label, get, function() set(); box.Refresh(); ns.RunOutOfCombat("demons", ns.LayoutDemons) end)
        items[#items + 1] = c
        return c
    end
    local lo = Text(box, "GameFontHighlight", "Expand:")
    lo:SetPoint("TOPLEFT", c2, "BOTTOMLEFT", 4, -14)
    local rV = Radio("Vertical", function() return ns.db.demon.orientation ~= "horizontal" end,
        function() ns.db.demon.orientation = "vertical"; ns.NormalizeDemonDirection() end)
    rV:SetPoint("LEFT", lo, "RIGHT", 10, 0)
    local rH = Radio("Horizontal", function() return ns.db.demon.orientation == "horizontal" end,
        function() ns.db.demon.orientation = "horizontal"; ns.NormalizeDemonDirection() end)
    rH:SetPoint("LEFT", rV.labelText, "RIGHT", 16, 0)
    local ld = Text(box, "GameFontHighlight", "Direction:")
    ld:SetPoint("TOPLEFT", lo, "BOTTOMLEFT", 0, -16)
    local rA = Radio("Up", function()
        local d = ns.db.demon.direction; return d == "up" or d == "left"
    end, function()
        ns.db.demon.direction = ns.db.demon.orientation == "horizontal" and "left" or "up"
    end)
    rA:SetPoint("LEFT", ld, "RIGHT", 10, 0)
    local rB = Radio("Down", function()
        local d = ns.db.demon.direction; return d == "down" or d == "right"
    end, function()
        ns.db.demon.direction = ns.db.demon.orientation == "horizontal" and "right" or "down"
    end)
    rB:SetPoint("LEFT", rA.labelText, "RIGHT", 16, 0)

    local ls = Text(box, "GameFontNormal", "Demons in the list (only learned demons appear):")
    ls:SetPoint("TOPLEFT", ld, "BOTTOMLEFT", 0, -16)
    local demonChecks = {}
    for i, d in ipairs(ns.DEMONS) do
        local c = MakeCheck(box, ns.SpellName(d.spell) or d.label, function() return ns.IsDemonShown(d.key) end,
            function(v) ns.SetDemonShown(d.key, v) end)
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        c:SetPoint("TOPLEFT", ls, "BOTTOMLEFT", -4 + col * 190, -6 - row * 26)
        c.icon = c:GetParent():CreateTexture(nil, "ARTWORK") -- on the panel: menu skins strip a checkbox's own textures
        rawset(c.icon, "fbpOwn", true)
        c.icon:SetSize(18, 18)
        c.icon:SetPoint("LEFT", c, "RIGHT", 2, 0)
        c.icon:SetTexture(ns.SpellTexture(d.spell) or 134400)
        c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        c.labelText:ClearAllPoints()
        c.labelText:SetPoint("LEFT", c.icon, "RIGHT", 4, 0)
        items[#items + 1] = c
    end

    local tip = NoNote(box)
    tip:SetPoint("TOPLEFT", ls, "BOTTOMLEFT", 0, -64)

    box.Refresh = function()
        local horizontal = ns.db.demon.orientation == "horizontal"
        rA.labelText:SetText(horizontal and "Left" or "Up")
        rB.labelText:SetText(horizontal and "Right" or "Down")
        for _, it in ipairs(items) do it.Refresh() end
    end
    box:Hide()
    return box
end

local function ShowPage(name)
    for key, page in pairs(pages) do page:SetShown(key == name) end
    local shown = pages[name]
    if shown and rawget(shown, "fbpOnShow") then shown.fbpOnShow() end
    for key, b in pairs(tabButtons) do
        if key == name then b:LockHighlight() else b:UnlockHighlight() end
    end
end

---------------------------------------------------------------------------
-- Search: every titled section, checkbox, slider and button, plus every
-- buff, proc and trinket in the data, found by typing a few letters
---------------------------------------------------------------------------
local TAB_DEFS = {
    { "general", "General" }, { "buffs", "Buffs" }, { "procs", "Procs" }, { "cooldowns", "Cooldowns" }, { "group", "Group buffs" },
    { "consumables", "Consumables" }, { "trinkets", "Trinkets" }, { "reagents", "Supplies" }, { "reputation", "Reputation" }, { "dungeons", "Dungeons" },
    { "utilities", "Utilities" },
}
local tabLabel, tabOrder = {}, {}
for i, def in ipairs(TAB_DEFS) do tabLabel[def[1]] = def[2]; tabOrder[def[1]] = i end

local function CleanText(t)
    t = tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("%s+", " ")
    return (t:gsub("^ ", ""):gsub(" $", ""))
end

local searchIndex, indexedCount
local function BuildSearchIndex()
    searchIndex, indexedCount = {}, #searchables
    local pageOf, seen = {}, {}
    for key, p in pairs(pages) do pageOf[p] = key end
    local function Add(e)
        e.label = CleanText(e.label)
        if e.label == "" then return end
        local id = e.tab .. "\0" .. (e.sub or "") .. "\0" .. e.label:lower()
        if seen[id] then return end
        seen[id] = true
        e.hay = (e.label .. " " .. (e.sub or "")):lower()
        searchIndex[#searchIndex + 1] = e
    end
    -- Widgets: walk up to the page; sub-tab boxes/panels name the middle part and know how to show themselves
    for _, s in ipairs(searchables) do
        local f, shows, sub, tab, guard = s.parent, {}, nil, nil, 0
        while type(f) == "table" and guard < 40 do
            guard = guard + 1
            if pageOf[f] then tab = pageOf[f]; break end
            local show, name = rawget(f, "fbpShow"), rawget(f, "fbpName")
            if type(show) == "function" then table.insert(shows, 1, show) end -- outermost first
            if not sub and type(name) == "string" then sub = name end
            f = f.GetParent and f:GetParent() or nil
        end
        if tab then Add({ tab = tab, sub = sub, label = s.text, shows = shows, widget = s.widget }) end
    end
    -- Data: rows that only exist once their sub-tab has been opened
    for _, c in pairs(ns.COOLDOWNS or {}) do
        for _, e in ipairs(c) do e.label = e.label or (e.spell and ns.SpellName(e.spell)) or e.name or e.key end
    end
    for _, pk in ipairs({ "buffs", "procs", "cooldowns" }) do
        local page = pages[pk]
        for class, list in pairs(ClassTable(pk)) do
            for _, e in ipairs(list) do
                if not e.hidden then
                    local ok, name
                    if pk == "cooldowns" then ok, name = true, e.label
                    else ok, _, name = pcall(pk == "buffs" and BuffRowInfo or ProcRowInfo, e) end
                    Add({ tab = pk, sub = ClassLabel(class), label = ok and name or e.label,
                          shows = { function() page.fbpSelect(class) end } })
                end
            end
        end
    end
    local catLabel = {}
    for _, c in ipairs(ns.TRINKET_CATEGORIES or {}) do catLabel[c.key] = c.label end
    for _, e in ipairs(ns.TRINKETS or {}) do
        local ok, name = pcall(ns.TrinketName, e)
        Add({ tab = "trinkets", sub = catLabel[e.cat], label = ok and type(name) == "string" and name or e.label,
              shows = { function() pages.trinkets.fbpSelect(e.cat) end } })
    end
    for _, spec in ipairs({ { "group", ns.GROUP_BUFFS, ns.groupPanels }, { "reagents", ns.REAGENTS, ns.reagentPanels } }) do
        local tab, data, panels = spec[1], spec[2], spec[3] or {}
        for class, list in pairs(data or {}) do
            local panel = panels[class]
            local show = panel and rawget(panel, "fbpShow")
            if type(show) == "function" then
                for _, e in ipairs(list) do
                    local name = e.label
                    if tab == "group" and e.spell then name = ns.SpellName(e.spell) or e.label end
                    Add({ tab = tab, sub = ClassLabel(class), label = name, shows = { show } })
                end
            end
        end
    end
end

-- Returns up to max matches: every word must appear; names that start with the query come first
function ns.SearchOptions(query, max)
    query = CleanText(query):lower()
    if query == "" then return {} end
    if not searchIndex or indexedCount ~= #searchables then BuildSearchIndex() end
    local words = {}
    for w in query:gmatch("%S+") do words[#words + 1] = w end
    local found = {}
    for _, e in ipairs(searchIndex) do
        local all = true
        for _, w in ipairs(words) do
            if not e.hay:find(w, 1, true) then all = false; break end
        end
        if all then found[#found + 1] = e end
    end
    table.sort(found, function(a, b)
        local sa, sb = a.label:lower():sub(1, #query) == query, b.label:lower():sub(1, #query) == query
        if sa ~= sb then return sa end
        if a.tab ~= b.tab then return (tabOrder[a.tab] or 99) < (tabOrder[b.tab] or 99) end
        if (a.sub or "") ~= (b.sub or "") then return (a.sub or "") < (b.sub or "") end
        return a.label < b.label
    end)
    max = max or 10
    local out = {}
    for i = 1, math.min(max, #found) do out[i] = found[i] end
    return out, #found
end

function ns.SearchResultPath(e)
    return tabLabel[e.tab] .. (e.sub and (" > " .. e.sub) or "") .. " > " .. e.label
end

local flash, flashToken
local function Flash(widget)
    if not (flash and widget) then return end
    flashToken = (flashToken or 0) + 1
    local token = flashToken
    flash:ClearAllPoints()
    flash:SetPoint("TOPLEFT", widget, "TOPLEFT", -4, 4)
    local label = rawget(widget, "labelText")
    flash:SetPoint("BOTTOMRIGHT", type(label) == "table" and label or widget, "BOTTOMRIGHT", 4, -4)
    flash:Show()
    ns.flashTarget = widget
    C_Timer.After(2, function() if flashToken == token then flash:Hide() end end)
end

-- Open the tab (and sub-tab) holding a search result, and point at it
function ns.GoToSearchResult(e)
    if not e then return end
    ShowPage(e.tab)
    for _, show in ipairs(e.shows or {}) do show() end
    ns.RefreshOptions()
    if e.widget then Flash(e.widget) end
end

---------------------------------------------------------------------------
-- Header popups: What's New, Donate, Support and Credits
---------------------------------------------------------------------------
function ns.ChangelogText()
    local current, lines = ns.Version(), {}
    for _, v in ipairs(ns.CHANGELOG or {}) do
        lines[#lines + 1] = "|cffffd100Version " .. v.version .. "|r" .. (v.version == current and "  |cff55ff55(this version)|r" or "")
        for _, n in ipairs(v.notes or {}) do lines[#lines + 1] = "  - " .. n end
        lines[#lines + 1] = " "
    end
    return table.concat(lines, "\n")
end

local popups = {}
-- Paint (or repaint) a popup's solid backing. ElvUI's frame skinning wipes the textures a frame
-- owns, so this runs again after the window is skinned.
local function PaintSolid(p)
    local skin = ns.MenuSkin and ns.MenuSkin()
    local c = skin and skin.flat and skin.window or { 0.05, 0.05, 0.05 }
    p.solid:SetColorTexture(c[1], c[2], c[3], 1)
    p.solid:SetAlpha(1)
    p.solid:Show()
end

local function MakePopup(title, w, h)
    local p = CreateFrame("Frame", nil, frame, "BasicFrameTemplateWithInset")
    p:SetSize(w, h)
    p:SetPoint("CENTER", frame, "CENTER", 0, 20)
    p:SetFrameStrata("DIALOG")
    p:EnableMouse(true)
    -- A solid backing under everything (1.3.1): the template's own background lets the options
    -- window show through, which made the text hard to read. Ours, so menu skins never hide it.
    local solid = p:CreateTexture(nil, "BACKGROUND", nil, -8)
    solid:SetPoint("TOPLEFT", 2, -2)
    solid:SetPoint("BOTTOMRIGHT", -2, 2)
    rawset(solid, "fbpOwn", true)
    p.solid = solid
    PaintSolid(p)
    popups[#popups + 1] = p
    local t = rawget(p, "TitleText")
    if type(t) ~= "table" or not t.SetText then
        t = Text(p, "GameFontHighlight")
        t:SetPoint("TOP", 0, -5)
    end
    t:SetText(title)
    p:Hide()
    return p
end

local function BuildWhatsNew()
    local p = MakePopup("What's New", 470, 420)
    local sf = CreateFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 14, -32)
    sf:SetPoint("BOTTOMRIGHT", -34, 12)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(410, 10)
    sf:SetScrollChild(child)
    local body = Text(child, "GameFontHighlight")
    body:SetPoint("TOPLEFT", 0, 0)
    body:SetWidth(410)
    body:SetJustifyH("LEFT")
    p.body = body
    p:SetScript("OnShow", function()
        body:SetText(ns.ChangelogText())
        child:SetHeight((body:GetStringHeight() or 0) + 10)
    end)
    return p
end

local function BuildCredits()
    local list = ns.CREDITS or {}
    local p = MakePopup("Credits", 420, 92 + #list * 34)
    local intro = Text(p, "GameFontHighlight", "ForeverBuffsAndProcs by Wickedjay. Thanks to:")
    intro:SetPoint("TOPLEFT", 18, -36)
    local prev = intro
    p.lines = {}
    for i, c in ipairs(list) do
        local line = Text(p, "GameFontHighlight", "|cffffd100" .. c.what .. "|r  by " .. c.who)
        line:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", i == 1 and 6 or 0, -10)
        line:SetWidth(380)
        line:SetJustifyH("LEFT")
        prev = line
        p.lines[i] = line
        if c.url then
            local u = Text(p, "GameFontDisableSmall", c.url)
            u:SetPoint("TOPLEFT", line, "BOTTOMLEFT", 0, -2)
            prev = u
        end
    end
    return p
end

-- A popup with a link in a copyable box (WoW can't open links): Donate, and Support (Discord, 1.8.2).
-- The box puts the link back if typed in. An empty link shows the "coming soon" text instead.
local function BuildLinkPopup(title, url, withLink, noLink)
    local p = MakePopup(title, 400, 170)
    local msg = Text(p, "GameFontHighlight")
    msg:SetPoint("TOPLEFT", 18, -36)
    msg:SetWidth(364)
    msg:SetJustifyH("LEFT")
    local box = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
    box:SetSize(340, 22)
    box:SetPoint("TOPLEFT", msg, "BOTTOMLEFT", 6, -12)
    box:SetAutoFocus(false)
    box:SetScript("OnTextChanged", function(self, user) if user then self:SetText(url()); self:HighlightText() end end)
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); p:Hide() end)
    local hint = NoNote(p)
    hint:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -8)
    p.box, p.msg = box, msg
    p:SetScript("OnShow", function()
        if url() ~= "" then
            msg:SetText(withLink)
            box:SetText(url()); box:Show()
            box:SetFocus(); box:HighlightText()
        else
            msg:SetText(noLink)
            box:Hide()
        end
    end)
    return p
end

local function BuildDonate()
    return BuildLinkPopup("Donate", function() return ns.DONATE_URL or "" end,
        "Thanks for using ForeverBuffsAndProcs! If you'd like to support it, here's the link:",
        "Thanks for using ForeverBuffsAndProcs!\n\nA donation link is coming soon. Thanks for the thought!")
end

local function BuildSupport()
    return BuildLinkPopup("Support", function() return ns.DISCORD_URL or "" end,
        "Questions, bug reports or ideas? Join the ForeverBuffsAndProcs Discord:",
        "Questions, bug reports or ideas?\n\nA Discord server is coming soon.")
end

---------------------------------------------------------------------------
-- Main window
---------------------------------------------------------------------------
local function HeaderButton(label, width, onClick)
    local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate") -- not a MakeButton: kept out of Search
    b:SetSize(width, 22)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

local function Build()
    frame = CreateFrame("Frame", "ForeverBuffsAndProcsOptions", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(830, 680) -- tabs wrap onto more rows when needed (the height grows to match)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)
    tinsert(UISpecialFrames, "ForeverBuffsAndProcsOptions") -- close with Escape
    local title = rawget(frame, "TitleText")
    if type(title) ~= "table" or not title.SetText then
        title = Text(frame, "GameFontHighlight")
        title:SetPoint("TOP", 0, -5)
    end
    title:SetText("ForeverBuffsAndProcs  |cff888888v" .. ns.Version() .. "|r")

    -- Header (like ElvUI): Movers, What's New, Donate, Support, Credits on the left, Search on the right
    local whatsNew, donate, support, credits = BuildWhatsNew(), BuildDonate(), BuildSupport(), BuildCredits()
    ns.whatsNewPopup, ns.donatePopup, ns.supportPopup, ns.creditsPopup = whatsNew, donate, support, credits
    local function Toggle(p) -- one popup at a time
        for _, o in ipairs({ whatsNew, donate, support, credits }) do if o ~= p then o:Hide() end end
        p:SetShown(not p:IsShown())
    end
    local movers = HeaderButton("Movers", 90, function()
        frame:Hide()
        if not ns.unlocked then ns.ToggleMoveMode() end
    end)
    movers:SetPoint("TOPLEFT", 14, -30)
    local newsBtn = HeaderButton("What's New", 100, function() Toggle(whatsNew) end)
    newsBtn:SetPoint("LEFT", movers, "RIGHT", 4, 0)
    local donateBtn = HeaderButton("Donate", 80, function() Toggle(donate) end)
    -- Green label so it stands out, like ElvUI's own Donate button. A colour code in the text,
    -- so hover (white highlight font) and menu skins can't turn it back to yellow.
    donateBtn:SetText("|cff00ff00Donate|r")
    donateBtn:SetPoint("LEFT", newsBtn, "RIGHT", 4, 0)
    -- Support (1.8.2): the Discord link, like Donate. Discord's colour, a lighter shade so it reads on grey.
    local supportBtn = HeaderButton("Support", 80, function() Toggle(support) end)
    supportBtn:SetText("|cff7289daSupport|r")
    supportBtn:SetPoint("LEFT", donateBtn, "RIGHT", 4, 0)
    local creditsBtn = HeaderButton("Credits", 80, function() Toggle(credits) end)
    creditsBtn:SetPoint("LEFT", supportBtn, "RIGHT", 4, 0)
    ns.headerButtons = { movers = movers, whatsNew = newsBtn, donate = donateBtn, support = supportBtn, credits = creditsBtn }

    local search = CreateFrame("EditBox", "ForeverBuffsAndProcsOptionsSearch", frame, "InputBoxTemplate")
    search:SetSize(200, 20)
    search:SetPoint("TOPRIGHT", -20, -31)
    search:SetAutoFocus(false)
    local placeholder = Text(search, "GameFontDisable", "Search options...")
    placeholder:SetPoint("LEFT", 4, 0)
    local searchLabel = Text(frame, "GameFontHighlight", "Search:")
    searchLabel:SetPoint("RIGHT", search, "LEFT", -10, 0)
    ns.optionsSearch = search

    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", 8, -92)
    content:SetPoint("BOTTOMRIGHT", -8, 8)

    local tabList = {}
    for _, def in ipairs(TAB_DEFS) do
        local key, label = def[1], def[2]
        local page = CreateFrame("Frame", nil, content)
        page:SetAllPoints()
        page:Hide()
        pages[key] = page
        local b = HeaderButton(label, 60, function() ShowPage(key) end)
        b.fbpTab = true
        tabButtons[key] = b
        tabList[#tabList + 1] = b
    end
    -- Each tab as wide as its name; a new row when the next one doesn't fit (1.8.0)
    local x, row, maxX = 14, 0, 830 - 14
    for _, b in ipairs(tabList) do
        local fs = b:GetFontString()
        local tw = fs and fs.GetStringWidth and fs:GetStringWidth()
        if type(tw) ~= "number" or tw <= 0 then tw = #(b:GetText() or "") * 7 end
        local w = math.max(60, math.ceil(tw) + 24)
        b:SetWidth(w)
        if x > 14 and x + w > maxX then x, row = 14, row + 1 end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -62 - row * 26)
        x = x + w + 4
    end
    ns.optionTabRows = row + 1
    content:ClearAllPoints()
    content:SetPoint("TOPLEFT", 8, -92 - row * 26)
    content:SetPoint("BOTTOMRIGHT", -8, 8)
    frame:SetHeight(680 + row * 26)

    BuildGeneral(pages.general)
    BuildClassPage(pages.buffs, "buffs")
    BuildGroup(pages.group)
    BuildConsumables(pages.consumables)
    BuildTrinkets(pages.trinkets)
    BuildReagents(pages.reagents)
    BuildReputation(pages.reputation)
    BuildDungeons(pages.dungeons)
    BuildClassPage(pages.procs, "procs")
    BuildClassPage(pages.cooldowns, "cooldowns")
    BuildUtilities(pages.utilities)

    ns.SkinMenu(frame) -- menu skin (MenuSkins.lua): after everything is built
    ns.SkinMenu(whatsNew); ns.SkinMenu(donate); ns.SkinMenu(support); ns.SkinMenu(credits) -- the popups are windows of their own
    for _, p in ipairs(popups) do PaintSolid(p) end -- popups stay solid whatever the skin did

    -- Search results list and the highlight, built after skinning so they keep their own look
    local results = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    results:SetPoint("TOPRIGHT", search, "BOTTOMRIGHT", 4, -4)
    results:SetSize(380, 20)
    results:SetFrameStrata("DIALOG")
    results:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    results:SetBackdropColor(0.06, 0.06, 0.06, 0.96)
    results:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)
    results:Hide()
    results.rows = {}
    ns.searchResultsFrame = results
    flash = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    flash:SetFrameStrata("DIALOG")
    flash:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
    flash:SetBackdropBorderColor(1, 0.82, 0, 1)
    flash:Hide()
    ns.searchFlash = flash

    local current = {}
    local function Pick(e)
        results:Hide()
        search:SetText("")
        search:ClearFocus()
        placeholder:Show()
        ns.GoToSearchResult(e)
    end
    local function UpdateResults()
        local text = search:GetText() or ""
        placeholder:SetShown(text == "" and not (search.HasFocus and search:HasFocus()))
        local list, total = ns.SearchOptions(text, 10)
        current = list
        if text == "" then results:Hide(); return end
        local shown = math.max(#list, 1)
        for i = 1, shown do
            local row = results.rows[i]
            if not row then
                row = CreateFrame("Button", nil, results)
                row:SetSize(372, 18)
                row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 18)
                local hl = row:CreateTexture(nil, "HIGHLIGHT")
                hl:SetAllPoints()
                hl:SetColorTexture(1, 0.82, 0, 0.15)
                row.text = Text(row, "GameFontHighlightSmall")
                row.text:SetPoint("LEFT", 4, 0)
                row.text:SetPoint("RIGHT", -4, 0)
                row.text:SetJustifyH("LEFT")
                row:SetScript("OnClick", function(self) if self.entry then Pick(self.entry) end end)
                results.rows[i] = row
            end
            local e = list[i]
            row.entry = e
            if e then
                row.text:SetText("|cff999999" .. tabLabel[e.tab] .. (e.sub and (" > " .. e.sub) or "") .. " >|r " .. e.label)
            else
                row.text:SetText("|cff888888No matching options|r")
            end
            row:Show()
        end
        for i = shown + 1, #results.rows do results.rows[i]:Hide() end
        results:SetHeight(8 + shown * 18 + ((total or 0) > #list and 14 or 0))
        results:Show()
    end
    ns.UpdateSearchResults = UpdateResults
    search:SetScript("OnTextChanged", function() UpdateResults() end)
    search:SetScript("OnEnterPressed", function(self)
        if current[1] then Pick(current[1]) else self:ClearFocus() end
    end)
    search:SetScript("OnEscapePressed", function(self)
        self:SetText(""); self:ClearFocus(); results:Hide(); placeholder:Show()
    end)
    search:SetScript("OnEditFocusGained", function() placeholder:Hide() end)
    search:SetScript("OnEditFocusLost", function(self) placeholder:SetShown((self:GetText() or "") == "") end)

    frame:SetScript("OnShow", function() ns.RefreshOptions() end)
    frame:SetScript("OnHide", function() results:Hide(); whatsNew:Hide(); donate:Hide(); support:Hide(); credits:Hide(); flash:Hide() end)
    ShowPage("general")
    frame:Hide()
end

local function SkinNew() -- rows built after the window was skinned get the same look (MenuSkins.lua)
    if frame and ns.SkinNewWidgets then ns.SkinNewWidgets(frame) end
end
ns.SkinNewOptionWidgets = SkinNew

function ns.RefreshOptions()
    if not frame or not frame:IsShown() then return end
    for _, fn in ipairs(refreshers) do fn() end
    SkinNew()
end

function ns.ShowOptionsPage(name)
    if not frame then Build() end
    frame:Show()
    ShowPage(name)
    ns.RefreshOptions()
end

function ns.ToggleOptions()
    if not frame then Build() end
    frame:SetShown(not frame:IsShown())
end

-- Entry in the game's Settings > AddOns list that opens the window
function ns.InitOptions()
    if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    local panel = CreateFrame("Frame")
    local t = Text(panel, "GameFontNormalLarge", "ForeverBuffsAndProcs")
    t:SetPoint("TOPLEFT", 16, -16)
    local d = Text(panel, "GameFontHighlight", "Type /fbp in chat, or click the button below.")
    d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -8)
    local b = MakeButton(panel, "Open options", 140, function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        if not frame then Build() end
        frame:Show()
    end)
    b:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -12)
    local category = Settings.RegisterCanvasLayoutCategory(panel, "ForeverBuffsAndProcs")
    Settings.RegisterAddOnCategory(category)
end
