local ADDON, ns = ...

--[[
  Loot sparkles (Utilities tab)

  Quest items: the game draws its own sparkle on lootable quest objects, but only while the
  outline mode is off, and picking a graphics preset turns the outline back on. We keep it off:
  at login, and about a second after a preset changes it (after combat if needed).

  Herbs, ore and quest objects: Blizzard's soft targeting picks the nearest thing you can interact
  with. We switch it on, and while the soft target is a node you want, we turn on the game's own
  gathering icon and the node's nameplate, and put a sparkle on it: gold, or grey when
  your skill is too low. Only that one node (the one the interact key would use) sparkles.

  Every CVar we change is saved first (ForeverBuffsAndProcsDB.cvarBackup) and put back when its
  option is switched off. Turning the quest sparkle off fully may need a game restart.
]]

local QUEST_CVARS = {
    outlineModeShowLootEffectWhenDisabled = "1",
    graphicsOutlineMode = "0",
    OutlineEngineMode = "0",
    raidGraphicsOutlineMode = "0",
    RAIDOutlineEngineMode = "0",
}
local NODE_CVARS = {
    SoftTargetInteract = "3",            -- always (not only with a gamepad)
    SoftTargetInteractRange = "60",      -- the game still stops at about 15 yards
    SoftTargetInteractArc = "2",
    SoftTargetInteractOnlyInRange = "0",
}
-- Switched on only while the soft target is a sparkling node, off otherwise: the nameplate the
-- sparkle sits on, and the game's own icon above the node. Left on all the time, that icon also
-- showed over quest givers and quest objects, doubling Questie's "!" and "?".
local TARGET_CVARS = {
    "SoftTargetNameplateInteract",
    "SoftTargetIconInteract",     -- the game's own gathering icon above the node
    "SoftTargetIconGameObject",
    "SoftTargetLowPriorityIcons",
}

-- Fallback when the tooltip doesn't say: herb names (English) and ore node endings
ns.HERB_NAMES = {}
for _, n in ipairs({ "Peacebloom", "Silverleaf", "Earthroot", "Mageroyal", "Briarthorn", "Stranglekelp",
    "Bruiseweed", "Wild Steelbloom", "Grave Moss", "Kingsblood", "Liferoot", "Fadeleaf", "Goldthorn",
    "Khadgar's Whisker", "Wintersbite", "Firebloom", "Purple Lotus", "Arthas' Tears", "Sungrass", "Blindweed",
    "Ghost Mushroom", "Gromsblood", "Golden Sansam", "Dreamfoil", "Mountain Silversage", "Plaguebloom",
    "Icecap", "Black Lotus", "Bloodthistle" }) do ns.HERB_NAMES[n] = true end
local ORE_ENDINGS = { "Vein$", "Deposit$", "Lode$" }

local function GetCV(name)
    local fn = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not fn then return nil end
    local ok, v = pcall(fn, name)
    return ok and v or nil
end

local function SetCV(name, value)
    local fn = (C_CVar and C_CVar.SetCVar) or SetCVar
    if not fn then return false end
    return (pcall(fn, name, value))
end

local function Backup()
    ns.root.cvarBackup = ns.root.cvarBackup or {}
    return ns.root.cvarBackup
end

-- Set a CVar, remembering what it was the first time we touch it
local function Apply(name, value)
    local cur = GetCV(name)
    if cur == nil then return end -- this client doesn't have it
    local bk = Backup()
    if bk[name] == nil then bk[name] = cur end
    if cur ~= value then SetCV(name, value) end
end

local function Restore(name)
    local bk = Backup()
    if bk[name] ~= nil then
        SetCV(name, bk[name])
        bk[name] = nil
    end
end

-- The game's own outline, switched on only while the soft target is a wanted node (1.8.4), so the node
-- is outlined in its real shape while quest items keep their sparkles the rest of the time (the quest
-- sparkle needs the outline off). The values we replaced are kept in ns.root.outlinePrev until we put
-- them back, so a logout while a node is outlined doesn't leave the outline on.
local OUTLINE_ON = {
    graphicsOutlineMode = "2",
    OutlineEngineMode = "2",
    raidGraphicsOutlineMode = "2",
    RAIDOutlineEngineMode = "2",
}

local function Opts() return ns.db and ns.db.utilities.sparkles end

local function NodeOutlineOn() return ns.root and ns.root.outlinePrev ~= nil end

local function SetNodeOutline(on)
    if InCombatLockdown() or on == NodeOutlineOn() then return end
    if on then
        local prev = {}
        for name, value in pairs(OUTLINE_ON) do
            local cur = GetCV(name)
            if cur ~= nil then
                prev[name] = cur
                if cur ~= value then SetCV(name, value) end
            end
        end
        ns.root.outlinePrev = prev
    else
        local prev = ns.root.outlinePrev
        ns.root.outlinePrev = nil -- first, so the quest sparkle check sees the outline as ours no more
        for name, value in pairs(prev or {}) do SetCV(name, value) end
    end
end

local function AnyNodes()
    local o = Opts()
    return o and (o.herbs or o.ore or o.objects)
end

---------------------------------------------------------------------------
-- Quest item sparkles
---------------------------------------------------------------------------
function ns.ApplyQuestSparkles()
    local o = Opts()
    if not o then return end
    ns.RunOutOfCombat("questsparkles", function()
        if NodeOutlineOn() then return end -- put right when the node outline ends
        for name, value in pairs(QUEST_CVARS) do
            if o.quest then Apply(name, value) else Restore(name) end
        end
    end)
end

local function QuestSparklesIntact()
    if NodeOutlineOn() then return true end -- the outline is on for a node, on purpose
    for name, value in pairs(QUEST_CVARS) do
        local cur = GetCV(name)
        if cur ~= nil and cur ~= value then return false end
    end
    return true
end

---------------------------------------------------------------------------
-- Herbs, ore and quest objects
---------------------------------------------------------------------------
local sparkle -- the sparkle frame shown on the soft target's nameplate
local current = { kind = nil, low = false } -- what the soft target is

local function CreateSparkle()
    local f = CreateFrame("Frame", "ForeverBuffsAndProcsNodeSparkle", UIParent)
    f:SetSize(44, 44)
    f:SetFrameStrata("LOW")
    f:EnableMouse(false)
    local glow = f:CreateTexture(nil, "BACKGROUND")
    glow:SetTexture("Interface\\Cooldown\\star4")
    glow:SetAllPoints()
    glow:SetBlendMode("ADD")
    f.glow = glow
    local star = f:CreateTexture(nil, "ARTWORK")
    star:SetTexture("Interface\\Cooldown\\star4")
    star:SetPoint("CENTER")
    star:SetSize(26, 26)
    star:SetBlendMode("ADD")
    f.star = star
    local spin = glow:CreateAnimationGroup()
    local r = spin:CreateAnimation("Rotation")
    r:SetDegrees(-360)
    r:SetDuration(6)
    spin:SetLooping("REPEAT")
    f.spin = spin
    local twinkle = star:CreateAnimationGroup()
    local a = twinkle:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.35)
    a:SetDuration(0.5)
    if a.SetSmoothing then a:SetSmoothing("IN_OUT") end
    twinkle:SetLooping("BOUNCE")
    f.twinkle = twinkle
    f:Hide()
    return f
end

-- Herb / ore / quest object, and whether the skill is too low, from the soft target's tooltip
-- (the name lists are only a fallback)
-- What the game tells us about the soft target: name, GUID, whether UnitExists says yes, tooltip lines.
-- Herbs and ore are game objects, not units: UnitExists can say no for them while UnitName and
-- UnitGUID still answer (1.8.4 fix: the UnitExists check alone meant no sparkle on any node).
local function SoftInfo()
    local function safe(fn, ...)
        if not fn then return nil end
        local ok, v = pcall(fn, ...)
        if ok and not (ns.IsSecret and ns.IsSecret(v)) then return v end
    end
    local info = {
        exists = safe(UnitExists, "softinteract"),
        name = safe(UnitName, "softinteract"),
        guid = safe(UnitGUID, "softinteract"),
    }
    if C_TooltipInfo and C_TooltipInfo.GetUnit then
        local ok, d = pcall(C_TooltipInfo.GetUnit, "softinteract")
        if ok and type(d) == "table" then info.lines = d.lines end
    end
    return info
end

function ns.ClassifySoftTarget()
    local info = SoftInfo()
    local name = type(info.name) == "string" and info.name or nil
    if not (info.exists or name or type(info.guid) == "string") then return nil end
    -- Herbs, ore and quest objects are game objects. NPCs (quest givers already have their "!" and "?",
    -- and Questie adds "0/1" lines to their tooltips) and players never get a sparkle.
    local guid = info.guid
    if type(guid) == "string" then
        local what = guid:match("^(%a+)")
        if what and what ~= "GameObject" then return nil end
    end
    local kind, low
    for _, line in ipairs(info.lines or {}) do
        local text = line.leftText
        if type(text) == "string" and not (ns.IsSecret and ns.IsSecret(text)) then
            local k = (text:find("Herbalism") and "herbs") or (text:find("Mining") and "ore")
                or (text:find("%d+%s*/%s*%d+") and "objects")
            if k and (k ~= "objects" or not kind) then
                kind = k
                local c = line.leftColor
                if k ~= "objects" and c and c.r and c.r > 0.9 and c.g < 0.3 then low = true end -- red: skill too low
            end
        end
    end
    if not kind and type(name) == "string" then
        if ns.HERB_NAMES[name] then kind = "herbs" end
        for _, pat in ipairs(ORE_ENDINGS) do if name:find(pat) then kind = "ore" end end
    end
    return kind, low
end

-- The soft target's nameplate: by its own token, or the plate whose unit is the soft target
local function SoftPlate()
    if not C_NamePlate then return nil end
    local plate = C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit("softinteract")
    if plate then return plate end
    if C_NamePlate.GetNamePlates and UnitIsUnit then
        for _, p in ipairs(C_NamePlate.GetNamePlates() or {}) do
            local token = p.namePlateUnitToken
            local ok, same = pcall(UnitIsUnit, token or "", "softinteract")
            if token and ok and same == true then return p end
        end
    end
end

local function PlaceSparkle()
    if not sparkle then return end
    local plate = SoftPlate()
    local o = Opts()
    -- With the outline on, the game outlines the node itself: no star on top
    if not (plate and current.kind and o and o[current.kind]) or (o.outline and NodeOutlineOn()) then
        sparkle:Hide(); sparkle.spin:Stop(); sparkle.twinkle:Stop()
        return
    end
    sparkle:ClearAllPoints()
    sparkle:SetPoint("CENTER", plate, "CENTER", 0, 0)
    local grey = current.low
    for _, t in ipairs({ sparkle.glow, sparkle.star }) do
        t:SetDesaturated(grey)
        if grey then t:SetVertexColor(0.7, 0.7, 0.7) else t:SetVertexColor(1, 0.85, 0.35) end
    end
    sparkle:Show(); sparkle.spin:Play(); sparkle.twinkle:Play()
end

function ns.UpdateNodeSparkle()
    local o = Opts()
    if not o then return end
    if not AnyNodes() then
        current.kind = nil
        if sparkle then PlaceSparkle() end
        return
    end
    sparkle = sparkle or CreateSparkle()
    local kind, low = ns.ClassifySoftTarget()
    current.kind, current.low = kind, low and true or false
    local want = kind and o[kind] and "1" or "0"
    if not InCombatLockdown() then
        for _, name in ipairs(TARGET_CVARS) do
            local cur = GetCV(name)
            if cur ~= nil and cur ~= want then SetCV(name, want) end
        end
    end
    SetNodeOutline(o.outline and want == "1" or false)
    PlaceSparkle()
end

function ns.ApplyNodeSparkles()
    if not Opts() then return end
    ns.RunOutOfCombat("nodesparkles", function()
        if AnyNodes() then
            for name, value in pairs(NODE_CVARS) do Apply(name, value) end
            for _, name in ipairs(TARGET_CVARS) do Apply(name, "0") end
        else
            SetNodeOutline(false)
            for name in pairs(NODE_CVARS) do Restore(name) end
            for _, name in ipairs(TARGET_CVARS) do Restore(name) end
        end
        ns.UpdateNodeSparkle()
    end)
end

function ns.ApplyLootSparkles()
    ns.ApplyQuestSparkles()
    ns.ApplyNodeSparkles()
end

function ns.DescribeLootSparkles()
    local o = Opts()
    if not o then return "not loaded" end
    local kind, low = ns.ClassifySoftTarget()
    -- What the game reports for the soft target, so a node that doesn't sparkle shows where it stops
    local info = SoftInfo()
    local lines = {}
    for i, line in ipairs(info.lines or {}) do
        if i > 4 then break end
        if type(line.leftText) == "string" and not (ns.IsSecret and ns.IsSecret(line.leftText)) then lines[#lines + 1] = line.leftText end
    end
    local target = (info.name or info.guid or info.exists) and ("%s [%s, exists %s, tooltip: %s]"):format(
        tostring(info.name), tostring(type(info.guid) == "string" and info.guid:match("^(%a+)") or info.guid),
        tostring(info.exists), #lines > 0 and table.concat(lines, " | ") or "none") or "nothing"
    local cvars = {}
    for _, n in ipairs({ "SoftTargetInteract", "SoftTargetNameplateInteract", "SoftTargetIconGameObject" }) do
        cvars[#cvars + 1] = n .. "=" .. tostring(GetCV(n))
    end
    return ("quest %s (outline off: %s), herbs %s, ore %s, quest objects %s, outline nodes %s (now %s); soft target: %s -> %s%s, nameplate %s, sparkle %s; %s"):format(
        tostring(o.quest), tostring(QuestSparklesIntact()), tostring(o.herbs), tostring(o.ore), tostring(o.objects),
        tostring(o.outline), NodeOutlineOn() and "on" or "off", target, tostring(kind or "not a node"), low and " (skill too low)" or "", SoftPlate() and "yes" or "no",
        (sparkle and sparkle:IsShown()) and "shown" or "hidden", table.concat(cvars, ", "))
end

do
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_LOGIN", "CVAR_UPDATE", "PLAYER_SOFT_INTERACT_CHANGED", "NAME_PLATE_UNIT_ADDED",
        "NAME_PLATE_UNIT_REMOVED", "PLAYER_REGEN_ENABLED", "SKILL_LINES_CHANGED" }) do pcall(f.RegisterEvent, f, e) end
    local pendingCheck = false
    f:SetScript("OnEvent", function(_, event, arg)
        if not Opts() then return end
        if event == "PLAYER_LOGIN" then
            -- logged out while a node was outlined: put the outline settings back first
            if ns.root.outlinePrev and not InCombatLockdown() then SetNodeOutline(false) end
            ns.ApplyLootSparkles()
        elseif event == "CVAR_UPDATE" then
            -- A graphics preset turned the outline back on: put it right about a second later
            if Opts().quest and not pendingCheck and (arg == nil or QUEST_CVARS[arg] ~= nil) and not QuestSparklesIntact() then
                pendingCheck = true
                C_Timer.After(1, function()
                    pendingCheck = false
                    ns.ApplyQuestSparkles()
                end)
            end
        elseif event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
            PlaceSparkle() -- the soft target's plate may have come or gone
        else
            ns.UpdateNodeSparkle()
        end
    end)
end
