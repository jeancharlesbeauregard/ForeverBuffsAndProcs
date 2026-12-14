local ADDON, ns = ...

--[[
  Group buffs (Group buffs tab): buffs you cast on others, out of combat only.
  One icon per buff, in the buff row. Its number is how many in range still need it; each click
  buffs the next one. With 2+ in range missing, the party-wide spell is used when you know it and
  have its reagent. Anyone's buff counts, any rank. Your own missing buff merges into the same
  icon (see Buffs.lua): you come first.

  Who counts:
    Priest, Mage, Druid buffs: your party (party1-4, which in a raid is your subgroup), plus pets if on.
    Paladin Blessings: the whole raid when in one (a Greater Blessing reaches every raid member of
    that class), otherwise your party. One Blessing per class, set in the Blessing grid.
    Warlock Soulstone (1.8.2): anyone in the raid or party, or you. One stone: yours on anyone counts.

  Preview: a fake party (tank, healer, 2 DPS) or a fake 40-player raid with every class of your
  faction, to set things up before a real group. Clicking a preview icon pretends to cast: it marks
  the fake players as buffed so you can watch the numbers drop. Joining a real group ends it.

  Every player is handled as a record:
    { unit, name, class, pet, sub (raid subgroup), tank, dead, offline, auras = { [name] = true } or nil,
      inRange = function(spellID) -> bool, sim = true for preview players }
]]

---------------------------------------------------------------------------
-- Settings helpers
---------------------------------------------------------------------------
function ns.IsGroupBuffEnabled(key)
    local v = ns.db.group.show[key]
    if v == nil then
        for _, list in pairs(ns.GROUP_BUFFS) do
            for _, e in ipairs(list) do
                if e.key == key then return e.default and true or false end
            end
        end
        return false
    end
    return v
end

function ns.SetGroupBuffEnabled(key, enabled)
    ns.db.group.show[key] = enabled and true or false
    ns.RequestBuffUpdate()
end

-- Which Blessing a class gets from you (one per class: a player keeps one Blessing per Paladin)
function ns.BlessingForClass(class)
    for _, key in ipairs(ns.BLESSING_KEYS) do
        local row = ns.db.group.blessings[key]
        if row and row[class] then return key end
    end
end

function ns.SetBlessingForClass(class, key, on)
    for _, k in ipairs(ns.BLESSING_KEYS) do
        ns.db.group.blessings[k] = ns.db.group.blessings[k] or {}
        if on then
            ns.db.group.blessings[k][class] = (k == key) -- ticking one unticks the others
        elseif k == key then
            ns.db.group.blessings[k][class] = false
        end
    end
    ns.RequestBuffUpdate()
end

---------------------------------------------------------------------------
-- Real players
---------------------------------------------------------------------------
local function IsPetUnit(unit)
    return unit == "pet" or unit:find("pet%d*$") ~= nil
end

-- Names of a unit's buffs, or nil when the game hides them right now.
-- mine = you cast it (sourceUnit "player"; kept when another copy of the same buff comes later)
local function AuraNames(unit)
    local names = {}
    for i = 1, 255 do
        local aura = C_UnitAuras.GetAuraDataByIndex(unit, i, "HELPFUL")
        if not aura then break end
        if ns.IsSecret(aura.name) then return nil end
        local src = aura.sourceUnit
        local mine = src ~= nil and not ns.IsSecret(src) and src == "player"
        local prev = names[aura.name]
        names[aura.name] = { expires = aura.expirationTime, duration = aura.duration,
            mine = mine or (type(prev) == "table" and prev.mine) or nil }
    end
    return names
end

local function TankNames()
    local set = {}
    for name in (ns.db.group.tankNames or ""):gmatch("[^,%s]+") do set[name:lower()] = true end
    return set
end

local function IsTankUnit(unit, tankNames)
    if UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit) == "TANK" then return true end
    if GetPartyAssignment then
        local ok, mt = pcall(GetPartyAssignment, "MAINTANK", unit)
        if ok and mt then return true end
    end
    local name = UnitName(unit)
    return name ~= nil and tankNames[name:lower()] == true
end

local function UnitInRangeFor(unit)
    return function(spellID)
        if C_Spell and C_Spell.IsSpellInRange then
            local ok, r = pcall(C_Spell.IsSpellInRange, spellID, unit)
            if ok and r ~= nil and not ns.IsSecret(r) then return r and true or false end
        end
        if UnitInRange then
            local ok, r, checked = pcall(UnitInRange, unit)
            if ok and checked and not ns.IsSecret(r) then return r and true or false end
        end
        return true -- can't tell: let the click try
    end
end

local function RealRecord(unit, tankNames)
    local _, class = UnitClass(unit)
    local pet = IsPetUnit(unit)
    local okA, auras = pcall(AuraNames, unit)
    local okP, power = pcall(UnitPowerType, unit)
    local okR, role = pcall(function() return UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit) end)
    return {
        unit = unit, name = UnitName(unit) or unit, class = (not pet) and class or nil, pet = pet,
        tank = not pet and IsTankUnit(unit, tankNames),
        role = okR and role or nil, healer = okR and role == "HEALER" or nil,
        dead = UnitIsDeadOrGhost(unit), offline = UnitIsConnected(unit) == false,
        auras = okA and auras or nil,
        powerMana = okP and power == 0,
        inRange = UnitInRangeFor(unit),
    }
end

local function RealParty()
    local list, tanks = {}, TankNames()
    for i = 1, 4 do
        if UnitExists("party" .. i) then list[#list + 1] = RealRecord("party" .. i, tanks) end
    end
    if ns.db.group.pets then
        if UnitExists("pet") then list[#list + 1] = RealRecord("pet", tanks) end
        for i = 1, 4 do
            if UnitExists("partypet" .. i) then list[#list + 1] = RealRecord("partypet" .. i, tanks) end
        end
    end
    return list
end

-- Everyone in the raid but you (no pets: they get no Blessings). Outside a raid: the party.
local function RealRaid()
    if not (IsInRaid and IsInRaid()) then
        local list = {}
        for _, r in ipairs(RealParty()) do if not r.pet then list[#list + 1] = r end end
        return list
    end
    local list, tanks = {}, TankNames()
    for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do
        local u = "raid" .. i
        if UnitExists(u) and not UnitIsUnit(u, "player") then list[#list + 1] = RealRecord(u, tanks) end
    end
    return list
end

---------------------------------------------------------------------------
-- Preview: fake party or raid
---------------------------------------------------------------------------
local NAMES = { "Aldric", "Brenna", "Corvin", "Dagny", "Eldon", "Fenna", "Garrick", "Hilda", "Ivo", "Jorun",
    "Kael", "Lysa", "Morrow", "Nyla", "Orrin", "Perrin", "Quilla", "Roderic", "Saela", "Torvin", "Ulla",
    "Varek", "Wren", "Xandor", "Yrsa", "Zoltan", "Ashka", "Bram", "Cyra", "Doran", "Elowen", "Faro",
    "Grimm", "Halia", "Isen", "Jaska", "Korra", "Lorn", "Mira", "Nesh", "Oska", "Pell", "Rook", "Sable" }
local TANKS = { WARRIOR = true, DRUID = true, PALADIN = true }
local HEALERS = { PRIEST = true, DRUID = true, PALADIN = true, SHAMAN = true }

local sim -- { kind = "party" | "raid", members = { records }, mySub = n }

local function FactionClasses()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local list = {}
    for _, c in ipairs(ns.CLASS_ORDER) do
        -- Classic rule: Shamans are Horde, Paladins are Alliance
        if not ((c == "SHAMAN" and faction == "Alliance") or (c == "PALADIN" and faction == "Horde")) then
            list[#list + 1] = c
        end
    end
    return list
end

local function Pick(list) return list[math.random(#list)] end

local function ClassesWhere(set)
    local list = {}
    for _, c in ipairs(FactionClasses()) do if set[c] then list[#list + 1] = c end end
    return list
end

-- Names of the buffs that matter to you, given to fake players at random ("another player buffed them")
local function BuffNamesForMe()
    local names = {}
    for _, e in ipairs(ns.GROUP_BUFFS[ns.playerClass] or {}) do names[#names + 1] = ns.SpellName(e.spell) end
    if ns.playerClass == "PALADIN" then
        for _, e in ipairs(ns.BUFFS.PALADIN) do
            if e.key:find("^bless_") then names[#names + 1] = ns.SpellName(e.spell) end
        end
    end
    if ns.playerClass == "WARLOCK" then names[#names + 1] = ns.SOULSTONE.buffs[1] end -- another Warlock's stone
    return names
end

local function FakeMember(class, role, used)
    local name
    repeat name = Pick(NAMES) .. (#used >= #NAMES and tostring(math.random(99)) or "") until not used[name]
    used[name] = true; used[#used + 1] = name
    local auras = {}
    for _, n in ipairs(BuffNamesForMe()) do
        local r = math.random()
        if r < 0.2 then
            auras[n] = true
        elseif r < 0.3 then -- buffed by "someone" a while ago: running low, to show the warnings
            auras[n] = { expires = GetTime() + math.random(25, 100), duration = 1800 }
        end
    end
    local far = math.random() < 0.1
    return {
        unit = "preview", name = name, class = class, tank = role == "tank", healer = role == "healer", sim = true,
        dead = math.random() < 0.04, auras = auras,
        powerMana = not ns.MANA_LESS_CLASSES[class],
        inRange = function() return not far end, far = far,
    }
end

local function AddPets(members, used)
    local owners = {}
    for i, m in ipairs(members) do owners[i] = m end
    for _, m in ipairs(owners) do
        if m.class == "HUNTER" or m.class == "WARLOCK" then
            members[#members + 1] = {
                unit = "preview", name = m.name .. "'s pet", pet = true, sim = true, sub = m.sub,
                auras = {}, powerMana = m.class == "WARLOCK", inRange = m.inRange,
            }
        end
    end
end

function ns.StartPreview(kind)
    if InCombatLockdown() then ns.Print("Can't start a preview in combat.") return end
    if IsInGroup and IsInGroup() then ns.Print("You're in a group: the icons already show your real one.") return end
    local used, members = {}, {}
    if kind == "raid" then
        local classes = FactionClasses()
        local list = {}
        for _, c in ipairs(classes) do list[#list + 1] = c; list[#list + 1] = c end -- every class at least twice
        while #list < 39 do list[#list + 1] = Pick(classes) end
        -- roles: 3 tanks (warriors first), then ~9 healers, the rest DPS
        local roles, tanks, healers = {}, 0, 0
        for i, c in ipairs(list) do
            if tanks < 3 and c == "WARRIOR" then roles[i] = "tank"; tanks = tanks + 1 end
        end
        for i, c in ipairs(list) do
            if not roles[i] and tanks < 3 and TANKS[c] then roles[i] = "tank"; tanks = tanks + 1 end
            if not roles[i] and healers < 9 and HEALERS[c] then roles[i] = "healer"; healers = healers + 1 end
        end
        for i, c in ipairs(list) do members[#members + 1] = FakeMember(c, roles[i] or "dps", used) end
        -- shuffle everyone (you included) into 8 subgroups of 5
        local slots = {}
        for i = 1, 40 do slots[i] = i end
        for i = 40, 2, -1 do local j = math.random(i); slots[i], slots[j] = slots[j], slots[i] end
        sim = { kind = "raid", members = members, mySub = math.floor((slots[40] - 1) / 5) + 1 }
        for i, m in ipairs(members) do m.sub = math.floor((slots[i] - 1) / 5) + 1 end
    else
        local roles = {
            { "tank", ClassesWhere(TANKS) }, { "healer", ClassesWhere(HEALERS) },
            { "dps", FactionClasses() }, { "dps", FactionClasses() },
        }
        for _, r in ipairs(roles) do
            local m = FakeMember(Pick(r[2]), r[1], used)
            m.sub = 1
            members[#members + 1] = m
        end
        sim = { kind = "party", members = members, mySub = 1 }
    end
    AddPets(members, used)
    ns.Print(kind == "raid" and ("Preview: fake 40-player raid, you're in group " .. sim.mySub .. ".")
        or "Preview: fake party (tank, healer, 2 DPS).")
    ns.UpdatePreviewLabel()
    ns.RequestBuffUpdate()
    ns.UpdatePreviewFrames()
end

function ns.StopPreview(quiet)
    if not sim then return end
    sim = nil
    if not quiet then ns.Print("Preview stopped.") end
    ns.UpdatePreviewLabel()
    ns.RequestBuffUpdate()
    ns.UpdatePreviewFrames()
end

function ns.PreviewKind() return sim and sim.kind end
function ns.PreviewMembers() return sim and sim.members end

local function SimParty()
    local list = {}
    for _, m in ipairs(sim.members) do
        if m.sub == sim.mySub and (not m.pet or ns.db.group.pets) then list[#list + 1] = m end
    end
    return list
end

local function SimRaid()
    local list = {}
    for _, m in ipairs(sim.members) do if not m.pet then list[#list + 1] = m end end
    return list
end

-- "Preview" note above the buff row
local label
function ns.UpdatePreviewLabel()
    if not ns.buffAnchor then return end
    if not label then
        label = ns.buffAnchor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("BOTTOM", ns.buffAnchor, "TOP", 0, 4)
    end
    if sim then
        label:SetText(sim.kind == "raid" and ("|cffffd100Preview: fake raid, group " .. sim.mySub .. "|r")
            or "|cffffd100Preview: fake party|r")
        label:Show()
    else
        label:Hide()
    end
end

---------------------------------------------------------------------------
-- Spells and reagents
---------------------------------------------------------------------------
local function KnownBest(spellID)
    local name = spellID and ns.SpellName(spellID)
    local k = name and (ns.known or ns.ScanSpellbook())[name]
    if k then return k.id, k.rank, name end
end

local function HasReagentFor(reagents, rank)
    if not reagents or #reagents == 0 then return true end
    local item = reagents[math.max(1, math.min(rank or 1, #reagents))]
    return C_Item.GetItemCount(item) > 0
end

local function Usable(r) return not r.dead and not r.offline end

-- Has the buff (by either name)? Returns has, secondsLeft when it's running out
local function BuffState(names, ...)
    for i = 1, select("#", ...) do
        local n = select(i, ...)
        local a = n and names[n]
        if a then
            local left = type(a) == "table" and ns.ExpiringLeft(a.expires, a.duration) or nil
            return true, left, type(a) == "table" and a or nil
        end
    end
    return false
end

---------------------------------------------------------------------------
-- Icons
---------------------------------------------------------------------------
-- how: "single" (first in range), "party" (party-wide: that player's subgroup), "class" (Greater Blessing)
local function SimCast(missing, how, buffName)
    return function()
        local first
        for _, m in ipairs(missing) do if m.inRange then first = m break end end
        if not first then return end
        for _, m in ipairs(missing) do
            local hit = (m == first)
                or (how == "party" and m.inRange and m.rec.sub == first.rec.sub)   -- that player's subgroup
                or (how == "class" and m.inRange and m.rec.class == first.rec.class) -- every player of that class
            if hit then m.rec.auras[buffName] = true end
        end
        ns.RequestBuffUpdate()
    end
end

local function MakeNeed(key, spellID, missing, castID, how, label, buffName)
    local inRange, names, far, low = {}, {}, {}, {}
    local soonest, warnIDs = nil, {}
    for _, m in ipairs(missing) do
        local label = m.left and (m.rec.name .. " (" .. ns.FormatLeft(m.left) .. ")") or m.rec.name
        if m.inRange then
            inRange[#inRange + 1] = m
            if m.left then low[#low + 1] = label else names[#names + 1] = label end
        else
            far[#far + 1] = label
        end
        if m.left then
            warnIDs[#warnIDs + 1] = key .. ":" .. m.rec.name .. "@" .. math.floor(m.aura.expires)
            if not soonest or m.aura.expires < soonest.expires then
                soonest = { expires = m.aura.expires, duration = m.aura.duration, left = m.left }
            end
        end
    end
    local lines = {}
    if #names > 0 then lines[#lines + 1] = "Needs it: " .. table.concat(names, ", ") end
    if #low > 0 then lines[#lines + 1] = "|cffffd100Running out:|r " .. table.concat(low, ", ") end
    if #far > 0 then lines[#lines + 1] = "|cff999999Out of range: " .. table.concat(far, ", ") .. "|r" end
    local preview = missing[1].rec.sim
    local need = {
        key = key, group = true, count = #inRange,
        texture = ns.SpellTexture(#inRange > 0 and castID or spellID), -- shows what the click casts,
        groupNames = names, groupFar = far,
        expiring = soonest, warnIDs = #warnIDs > 0 and warnIDs or nil,
    }
    for _, l in ipairs(low) do names[#names + 1] = l end -- merged tooltip lists them too
    if #inRange == 0 then
        need.info = true
        need.missingItem = true -- greyed out: nobody to click on
        need.tip = (label or "") .. "\n" .. table.concat(lines, "\n")
        return need
    end
    local how_text = how == "party" and "party-wide version" or how == "class" and ("Greater Blessing (every " ..
        ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[inRange[1].rec.class]) or tostring(inRange[1].rec.class)) .. ")")
        or inRange[1].rec.name
    need.tip = table.concat(lines, "\n") .. "\nClick: " .. how_text
    if preview then
        need.simClick = SimCast(missing, how, buffName)
        need.tip = "|cffffd100Preview: clicking pretends to cast.|r\n" .. need.tip
    else
        need.spellID = castID
        need.unit = inRange[1].rec.unit
    end
    return need
end

---------------------------------------------------------------------------
-- Warlock: Soulstone (1.8.2). Keep yours on someone: the names typed in, else a healer, else anyone who
-- can resurrect (1.8.4), else you.
---------------------------------------------------------------------------
local function Squash(s) return (s:lower():gsub("[%s%-]", "")) end

-- The Soulstone buff in a record's auras (true or { expires, duration, mine }), or nil
local function SoulstoneAura(auras)
    if not auras then return nil end
    for _, want in ipairs(ns.SOULSTONE.buffs) do
        local w = Squash(want)
        for name, a in pairs(auras) do
            if Squash(name) == w then return a, name end
        end
    end
end

-- Best soulstone in the bags: by item ID, else any bag item with "Soulstone" in its name
local function SoulstoneItem()
    for _, id in ipairs(ns.SOULSTONE.items) do
        if C_Item.GetItemCount(id) > 0 then return id end
    end
    local word = ns.SOULSTONE.itemWord
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local name = info and info.itemID and C_Item.GetItemNameByID(info.itemID)
            if name and name:find(word, 1, true) then return info.itemID end
        end
    end
end

-- The best Create Soulstone you know (rank names differ, so each ID is checked)
local function KnownCreateSoulstone()
    local known = ns.known or ns.ScanSpellbook()
    for _, id in ipairs(ns.SOULSTONE.create) do
        if IsPlayerSpell and IsPlayerSpell(id) then return id end
        local name = ns.SpellName(id)
        local k = name and known[name]
        if k and k.id == id then return id end
    end
end

-- Seconds left on an item's cooldown (0 = ready), and its start and length
local function ItemCooldownLeft(itemID)
    local ok, start, duration = pcall(C_Container.GetItemCooldown, itemID)
    if ok and type(start) == "number" and type(duration) == "number" and not ns.IsSecret(duration) and duration > 2 then
        start = ns.CooldownStart(start)
        return start + duration - GetTime(), start, duration
    end
    return 0
end

local function IsHealerRecord(r)
    if r.healer then return true end
    if r.role and r.role ~= "NONE" and r.role ~= "" then return false end -- marked tank or damage
    for _, c in ipairs(ns.SOULSTONE.healers) do if r.class == c then return true end end
    return false
end

-- You, as a record (the Soulstone can go on you)
local function SelfRecord()
    if sim then
        sim.me = sim.me or { unit = "preview", name = UnitName("player") or "You", class = ns.playerClass, sim = true,
            auras = {}, inRange = function() return true end, self = true }
        return sim.me
    end
    local r = RealRecord("player", {})
    r.self, r.inRange = true, function() return true end
    return r
end

-- Can the soulstone reach this player? (1.8.4 fix) By the soulstone item's own range, else the party
-- range check. Not Create Soulstone's range: it has no target, so the game said "out of range" for
-- every other player, and the stone always went on you.
local function StoneInRange(r, stone)
    if r.self then return true end
    if r.sim then return r.inRange() end
    if stone and C_Item and C_Item.IsItemInRange then
        local ok, v = pcall(C_Item.IsItemInRange, stone, r.unit)
        if ok and type(v) == "boolean" and not ns.IsSecret(v) then return v end
    end
    if UnitInRange then
        local ok, v, checked = pcall(UnitInRange, r.unit)
        if ok and checked and not ns.IsSecret(v) then return v and true or false end
    end
    return true -- can't tell: let the click try
end

local function SoulstoneNeed(everyone)
    local o = ns.db.group.soulstone
    if not o or not o.enabled then return nil, "off" end
    if ns.playerClass ~= "WARLOCK" then return nil end
    local createID = KnownCreateSoulstone()
    if not createID then return nil, "Create Soulstone not known" end
    if o.instancesOnly and not sim then
        local inside, kind = false, nil
        if IsInInstance then inside, kind = IsInInstance() end
        if not (inside and (kind == "party" or kind == "raid")) then return nil, "not in a dungeon or raid" end
    end
    -- Yours already on someone?
    local holder, aura
    for _, r in ipairs(everyone) do
        local a = SoulstoneAura(r.auras)
        if type(a) == "table" and a.mine then holder, aura = r, a break end
    end
    local target, left, far = nil, nil, {}
    local stone = SoulstoneItem()
    if holder then
        left = ns.ExpiringLeft(aura.expires, aura.duration)
        if not left then
            local t = (aura.expires and aura.expires > 0) and (" (" .. ns.FormatLeft(aura.expires - GetTime()) .. " left)") or ""
            return nil, "on " .. holder.name .. t
        end
        if not Usable(holder) then return nil, "on " .. holder.name .. ", running out (dead or offline)" end
        if StoneInRange(holder, stone) then target = holder else far[1] = holder.name end
    else
        -- Who gets it: the typed names in order, then healers; never someone with a stone already.
        -- You only when the group has nobody of those (1.8.4: not when your healer is just out of range).
        local wanted = {}
        for name in (o.names or ""):gmatch("[^,]+") do
            name = name:gsub("^%s+", ""):gsub("%s+$", "")
            if name ~= "" then wanted[#wanted + 1] = name:lower() end
        end
        local order = {}
        for _, w in ipairs(wanted) do
            for _, r in ipairs(everyone) do
                if r.name and r.name:lower():gsub("%-.*$", "") == w then order[#order + 1] = r end
            end
        end
        for _, r in ipairs(everyone) do if not r.self and r.healer then order[#order + 1] = r end end
        for _, r in ipairs(everyone) do if not r.self and not r.healer and IsHealerRecord(r) then order[#order + 1] = r end end
        -- then anyone who can resurrect, even marked as damage or tank (a Shadow Priest, a Paladin tank...)
        local listed = {}
        for _, r in ipairs(order) do listed[r] = true end
        for _, c in ipairs(ns.SOULSTONE.healers) do
            for _, r in ipairs(everyone) do
                if not r.self and not listed[r] and r.class == c then order[#order + 1] = r; listed[r] = true end
            end
        end
        local function Pick(list)
            for _, r in ipairs(list) do
                if Usable(r) and not r.pet and SoulstoneAura(r.auras) == nil and r.auras then
                    if StoneInRange(r, stone) then return r end
                    far[#far + 1] = r.name
                end
            end
        end
        target = Pick(order)
        if not target and #far == 0 then -- nobody named, no healer and nobody who can resurrect: you
            local mine = {}
            for _, r in ipairs(everyone) do if r.self then mine[1] = r end end
            target = Pick(mine)
        end
        if not target and #far == 0 then return nil, "everyone it could go on has a Soulstone" end
    end

    local need = { key = "soulstone", texture = (stone and C_Item.GetItemIconByID(stone)) or ns.SpellTexture(createID) or ns.SOULSTONE.icon }
    -- On cooldown: hidden (the author's choice, 1.8.4); it comes back with the gold glow when ready
    local cdLeft = stone and ItemCooldownLeft(stone) or 0
    if cdLeft > 0 then
        return nil, "soulstone on cooldown (" .. ns.FormatLeft(cdLeft) .. "): hidden until ready"
    end
    if left then
        need.expiring = { expires = aura.expires, duration = aura.duration, left = left }
        need.warnIDs = { "soulstone:" .. holder.name .. "@" .. math.floor(aura.expires) }
    end
    local what = left and ("Your Soulstone on " .. holder.name .. " runs out in " .. ns.FormatLeft(left) .. ".")
        or "Your Soulstone isn't on anyone in the group."
    if not target then
        need.info, need.missingItem = true, true -- greyed: nobody in range
        need.tip = what .. "\n|cff999999Out of range: " .. table.concat(far, ", ") .. "|r"
        return need, "missing, nobody in range (" .. table.concat(far, ", ") .. ")"
    end
    local who = target.self and "yourself" or target.name
    need.readyGlow = not left or nil -- off cooldown and missing: the gold glow (running low keeps the warning look)
    if stone then
        need.itemID = stone
        need.tip = what .. "\nClick: Soulstone " .. who .. "."
        if target.sim then
            need.simClick = function()
                local name = ns.SOULSTONE.buffs[1]
                for _, r in ipairs(everyone) do -- one stone: off anyone else
                    local a, key = SoulstoneAura(r.auras)
                    if type(a) == "table" and a.mine then r.auras[key] = nil end
                end
                target.auras[name] = { expires = GetTime() + 1800, duration = 1800, mine = true }
                ns.RequestBuffUpdate()
            end
            need.tip = "|cffffd100Preview: clicking pretends to cast.|r\n" .. need.tip
        else
            need.macro = "/use [@" .. target.unit .. "] item:" .. stone
        end
        return need, (left and "running out on " or "missing, click puts it on ") .. who
    end
    -- No stone in the bags: make one first (needs a Soul Shard)
    if C_Item.GetItemCount(ns.SOUL_SHARD_ITEM) <= 0 then
        need.info, need.missingItem = true, true
        need.tip = what .. "\nNo soulstone in your bags, and no Soul Shard to make one."
        return need, "missing, no soulstone and no soul shard"
    end
    need.spellID, need.unit = createID, "player"
    need.tip = what .. "\nNo soulstone in your bags. Click to create one, then click again to put it on " .. who .. "."
    if target.sim then
        need.simClick = function() ns.Print("Preview: a soulstone would be created now.") end
        need.spellID = nil
    end
    return need, "missing, no soulstone in bags: click creates one (for " .. who .. ")"
end

---------------------------------------------------------------------------
-- Evaluation
---------------------------------------------------------------------------
local function ComputeGroupNeeds()
    local needs, debug = {}, {}
    if not ns.db.group.enabled then return needs, { "group buffs: off" } end
    local party = sim and SimParty() or RealParty()
    local raid = sim and SimRaid() or RealRaid()
    local where = sim and ("preview " .. sim.kind) or (IsInRaid and IsInRaid() and "raid" or "party")
    if #party == 0 and #raid == 0 then return needs, { "group buffs: no group" } end
    debug[1] = "group buffs: " .. where .. ", " .. #party .. " in my party"

    -- Priest, Mage, Druid: your party
    for _, entry in ipairs(ns.GROUP_BUFFS[ns.playerClass] or {}) do
        local spellID, _, spellName = KnownBest(entry.spell)
        if not ns.IsGroupBuffEnabled(entry.key) then
            debug[#debug + 1] = entry.key .. " - off"
        elseif not spellID then
            debug[#debug + 1] = entry.key .. " - spell not known"
        else
            local groupID, groupRank, groupName = KnownBest(entry.groupSpell)
            groupName = groupName or (entry.groupSpell and ns.SpellName(entry.groupSpell))
            local missing = {}
            for _, r in ipairs(party) do
                local names = r.auras
                local wanted = Usable(r) and names
                    and (not entry.mana or r.powerMana)
                    and (not entry.tanks or r.tank)
                if wanted then
                    local has, left, aura = BuffState(names, spellName, groupName)
                    if not has or left then
                        missing[#missing + 1] = { rec = r, inRange = r.inRange(spellID), left = left, aura = aura }
                    end
                end
            end
            if #missing > 0 then
                local inRangeCount = 0
                for _, m in ipairs(missing) do if m.inRange then inRangeCount = inRangeCount + 1 end end
                local useGroup = ns.db.group.useGroupSpells and groupID and inRangeCount >= 2
                    and HasReagentFor(entry.reagents, groupRank)
                needs[#needs + 1] = MakeNeed(entry.key, spellID, missing, useGroup and groupID or spellID,
                    useGroup and "party" or "single", entry.label, spellName)
                debug[#debug + 1] = ("%s - %d missing (%d in range)%s"):format(entry.key, #missing, inRangeCount, useGroup and ", party-wide" or "")
            else
                debug[#debug + 1] = entry.key .. " - everyone has it"
            end
        end
    end

    -- Paladin: one Blessing per class, across the whole raid
    if ns.playerClass == "PALADIN" then
        local byKey = {}
        for _, e in ipairs(ns.BUFFS.PALADIN) do byKey[e.key] = e end
        local missingBy = {}
        for _, r in ipairs(raid) do
            local key = r.class and not r.pet and ns.BlessingForClass(r.class)
            if key and r.auras and Usable(r) then
                local e = byKey[key]
                local spellID, _, spellName = KnownBest(e.spell)
                local greaterName = e.group and ns.SpellName(e.group[1])
                local has, left, aura = BuffState(r.auras, spellName, greaterName)
                if spellID and (not has or left) then
                    missingBy[key] = missingBy[key] or {}
                    table.insert(missingBy[key], { rec = r, inRange = r.inRange(spellID), left = left, aura = aura })
                end
            end
        end
        for _, key in ipairs(ns.BLESSING_KEYS) do
            local missing = missingBy[key]
            if missing then
                local e = byKey[key]
                local spellID, _, spellName = KnownBest(e.spell)
                local greaterID = KnownBest(e.group and e.group[1])
                local useGreater = ns.db.group.useGroupSpells and greaterID and C_Item.GetItemCount(ns.SYMBOL_OF_KINGS) > 0
                needs[#needs + 1] = MakeNeed(key, spellID, missing, useGreater and greaterID or spellID,
                    useGreater and "class" or "single", e.label, spellName)
                debug[#debug + 1] = ("%s - %d missing%s"):format(key, #missing, useGreater and ", Greater" or "")
            end
        end
        if not next(missingBy) then debug[#debug + 1] = "blessings - everyone has theirs" end
    end

    -- Warlock: Soulstone on someone in the whole group (you included)
    if ns.playerClass == "WARLOCK" then
        local everyone = { SelfRecord() }
        for _, r in ipairs(raid) do everyone[#everyone + 1] = r end
        local okS, need, why = pcall(SoulstoneNeed, everyone)
        if okS and need then needs[#needs + 1] = need end
        debug[#debug + 1] = "soulstone - " .. tostring(okS and why or ("error: " .. tostring(need)))
    end
    if sim and ns.UpdatePreviewFrames then ns.UpdatePreviewFrames() end
    return needs, debug
end
ns.ComputeGroupNeeds = ComputeGroupNeeds

function ns.DescribeGroup()
    local ok, _, debug = pcall(ComputeGroupNeeds)
    if not ok then return { "group buffs error: " .. tostring(_) } end
    local lines = {}
    for i, l in ipairs(debug) do lines[i] = (i == 1 and "" or "  ") .. l end
    return lines
end

function ns.InitGroup()
    -- UNIT_AURA for party and pet units only (not every nameplate)
    local units = { "party1", "party2", "party3", "party4", "pet", "partypet1", "partypet2", "partypet3", "partypet4" }
    for i = 1, #units, 2 do
        local g = CreateFrame("Frame")
        g:RegisterUnitEvent("UNIT_AURA", units[i], units[i + 1])
        g:SetScript("OnEvent", function() ns.RequestBuffUpdate(0.2) end)
    end
    local f = CreateFrame("Frame")
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    f:RegisterEvent("UNIT_PET")
    pcall(f.RegisterEvent, f, "UNIT_CONNECTION")
    pcall(f.RegisterEvent, f, "PLAYER_ROLES_ASSIGNED")
    f:SetScript("OnEvent", function(_, event)
        if event == "GROUP_ROSTER_UPDATE" and sim and IsInGroup and IsInGroup() then
            ns.StopPreview(true)
            ns.Print("You joined a group, so the preview stopped.")
        end
        ns.RequestBuffUpdate(0.2)
    end)
    -- In a raid, Blessings look at all 40: their auras change without a party UNIT_AURA, so the
    -- 3-second buff ticker picks those up.
end
function ns.PreviewMySub() return sim and sim.mySub end

---------------------------------------------------------------------------
-- Fake unit frames while previewing (1.2.0), like a raid-frame addon's test mode
---------------------------------------------------------------------------
local FW, FH, GAP, PAD, HEAD = 86, 34, 3, 8, 22 -- frame size, gap, window padding, title height
local ICON = 11
local win, frames, colHeads = nil, {}, {}

local function ClassRGB(class)
    local c = RAID_CLASS_COLORS and class and RAID_CLASS_COLORS[class]
    if c and type(c.r) == "number" then return c.r, c.g, c.b end
    return 0.5, 0.5, 0.5
end

-- Your buffs this player should have: { name, icon, has, low }, by the same rules as the icons
local function BuffsFor(rec)
    local list = {}
    if rec.pet or rec.me then return list end
    local alive = Usable(rec)
    for _, entry in ipairs(ns.GROUP_BUFFS[ns.playerClass] or {}) do
        local spellID, _, spellName = KnownBest(entry.spell)
        if spellID and ns.IsGroupBuffEnabled(entry.key) and rec.sub == sim.mySub and alive
            and (not entry.mana or rec.powerMana) and (not entry.tanks or rec.tank) then
            local groupName = entry.groupSpell and ns.SpellName(entry.groupSpell)
            local has, left = BuffState(rec.auras, spellName, groupName)
            list[#list + 1] = { name = spellName, key = entry.key, icon = ns.SpellTexture(spellID), has = has and not left, low = left }
        end
    end
    if ns.playerClass == "PALADIN" and alive then
        local key = ns.BlessingForClass(rec.class)
        for _, e in ipairs(ns.BUFFS.PALADIN) do
            if e.key == key then
                local spellID, _, spellName = KnownBest(e.spell)
                if spellID then
                    local has, left = BuffState(rec.auras, spellName, e.group and ns.SpellName(e.group[1]))
                    list[#list + 1] = { name = spellName, key = key, icon = ns.SpellTexture(spellID), has = has and not left, low = left }
                end
            end
        end
    end
    return list
end

local function FrameTooltip(self)
    local rec = self.rec
    if not rec or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(rec.name, ClassRGB(rec.class))
    local role = rec.me and "You" or rec.tank and "Tank" or rec.healer and "Healer" or "Damage"
    GameTooltip:AddLine(role .. (rec.sub and (", group " .. rec.sub) or ""), 0.8, 0.8, 0.8)
    if rec.dead then GameTooltip:AddLine("Dead", 1, 0.3, 0.3) end
    if rec.far then GameTooltip:AddLine("Out of range", 0.6, 0.6, 0.6) end
    for _, b in ipairs(self.buffs or {}) do
        if b.has then GameTooltip:AddLine("Has " .. b.name, 0.3, 1, 0.3)
        elseif b.low then GameTooltip:AddLine(b.name .. " running out (" .. ns.FormatLeft(b.low) .. ")", 1, 0.82, 0)
        else GameTooltip:AddLine("Missing " .. b.name, 1, 0.3, 0.3) end
    end
    if self.canClick then GameTooltip:AddLine("Click: pretend to give them your missing buffs.", 0.6, 0.8, 1) end
    GameTooltip:Show()
end

local function MakeFrame(i)
    local f = CreateFrame("Button", nil, win, "BackdropTemplate")
    f:SetSize(FW, FH)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    f:SetBackdropBorderColor(0, 0, 0, 1)
    f.bar = f:CreateTexture(nil, "ARTWORK") -- class colour
    f.bar:SetPoint("TOPLEFT", 1, -1)
    f.bar:SetPoint("BOTTOMRIGHT", -1, 1)
    f.bar:SetTexture("Interface\\Buttons\\WHITE8x8")
    f.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.name:SetPoint("TOPLEFT", 4, -4)
    f.name:SetPoint("TOPRIGHT", -14, -4)
    f.name:SetJustifyH("LEFT")
    f.role = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.role:SetPoint("TOPRIGHT", -3, -4)
    f.state = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.state:SetPoint("BOTTOMRIGHT", -3, 3)
    f.icons = {}
    for j = 1, 4 do
        local ic = f:CreateTexture(nil, "OVERLAY")
        ic:SetSize(ICON, ICON)
        ic:SetPoint("BOTTOMLEFT", 3 + (j - 1) * (ICON + 2), 3)
        ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local edge = f:CreateTexture(nil, "ARTWORK", nil, 7) -- red = missing, yellow = running out
        edge:SetPoint("TOPLEFT", ic, "TOPLEFT", -1, 1)
        edge:SetPoint("BOTTOMRIGHT", ic, "BOTTOMRIGHT", 1, -1)
        edge:SetTexture("Interface\\Buttons\\WHITE8x8")
        ic.edge = edge
        f.icons[j] = ic
    end
    f:SetScript("OnEnter", FrameTooltip)
    f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f:SetScript("OnClick", function(self)
        local rec = self.rec
        if not (sim and rec and self.canClick) then return end
        for _, b in ipairs(self.buffs or {}) do if not b.has then rec.auras[b.name] = true end end
        ns.RequestBuffUpdate()
        ns.UpdatePreviewFrames()
    end)
    frames[i] = f
    return f
end

local function BuildWindow()
    win = CreateFrame("Frame", "ForeverBuffsAndProcsPreviewFrames", UIParent, "BackdropTemplate")
    win:SetFrameStrata("MEDIUM")
    win:SetClampedToScreen(true)
    win:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    win:SetBackdropColor(0.06, 0.06, 0.06, 0.9)
    win:SetBackdropBorderColor(0, 0, 0, 1)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local cx, cy = self:GetCenter()
        local ux, uy = UIParent:GetCenter()
        if cx and ux then ns.db.group.previewPos = { x = math.floor(cx - ux + 0.5), y = math.floor(cy - uy + 0.5) } end
    end)
    win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    win.title:SetPoint("TOPLEFT", PAD, -6)
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function() ns.StopPreview() if ns.RefreshOptions then ns.RefreshOptions() end end)
    win.close = close
    win.hint = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.hint:SetPoint("BOTTOMLEFT", PAD, 5)
    win.hint:SetText("")
    win.hint:Hide() -- 1.7.0: no explanatory text in the menus
    win:Hide()
    ns.previewFrameWindow = win
end

-- Who goes where: party = one column (you first); raid = 8 group columns of 5 (you in yours)
local function Columns()
    local me = { me = true, name = (UnitName("player")) or "You", class = ns.playerClass, sub = sim.mySub, auras = {} }
    local cols = {}
    if sim.kind == "raid" then
        for g = 1, 8 do cols[g] = {} end
        table.insert(cols[sim.mySub], me)
        for _, m in ipairs(sim.members) do
            if not m.pet and m.sub and cols[m.sub] then table.insert(cols[m.sub], m) end
        end
    else
        cols[1] = { me }
        for _, m in ipairs(sim.members) do
            if not m.pet or ns.db.group.pets then table.insert(cols[1], m) end
        end
    end
    return cols
end

function ns.UpdatePreviewFrames()
    if not sim or not ns.db.group.previewFrames then
        if win then win:Hide() end
        return
    end
    if not win then BuildWindow() end
    local cols = Columns()
    local raid = sim.kind == "raid"
    local rows = 0
    for _, c in ipairs(cols) do rows = math.max(rows, #c) end
    local headH = raid and 14 or 0
    win:SetSize(PAD * 2 + #cols * FW + (#cols - 1) * GAP, HEAD + headH + rows * FH + (rows - 1) * GAP + PAD + 14)
    win:ClearAllPoints()
    local pos = ns.db.group.previewPos
    win:SetPoint("CENTER", UIParent, "CENTER", pos and pos.x or -430, pos and pos.y or 120)
    win.title:SetText(raid and ("Preview: fake raid (you're in group " .. sim.mySub .. ")") or "Preview: fake party")
    local n = 0
    for ci, col in ipairs(cols) do
        local x = PAD + (ci - 1) * (FW + GAP)
        if raid then
            local h = colHeads[ci] or win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            colHeads[ci] = h
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", win, "TOPLEFT", x + 2, -HEAD)
            h:SetText((ci == sim.mySub and "|cffffd100" or "|cff888888") .. "Group " .. ci .. "|r")
            h:Show()
        end
        for ri, rec in ipairs(col) do
            n = n + 1
            local f = frames[n] or MakeFrame(n)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", win, "TOPLEFT", x, -(HEAD + headH + (ri - 1) * (FH + GAP)))
            f.rec = rec
            local r, g, b = ClassRGB(rec.class)
            if rec.pet then r, g, b = 0.35, 0.6, 0.35 end
            f.bar:SetVertexColor(r * 0.75, g * 0.75, b * 0.75, 1)
            if rec.dead then f.bar:SetVertexColor(0.25, 0.25, 0.25, 1) end
            f.name:SetText(rec.me and ((rec.name or "You") .. " (you)") or rec.name or "?")
            f.role:SetText(rec.tank and "|cff66aaffT|r" or rec.healer and "|cff66ff66H|r" or "")
            f.state:SetText(rec.dead and "|cffff5555DEAD|r" or "")
            f:SetAlpha((rec.far and not rec.dead) and 0.45 or 1)
            f.buffs = BuffsFor(rec)
            local missing = false
            for j, ic in ipairs(f.icons) do
                local bf = f.buffs[j]
                if bf then
                    ic:SetTexture(bf.icon or 134400)
                    ic:SetDesaturated(not bf.has and not bf.low)
                    if bf.has then ic.edge:SetVertexColor(0, 0, 0, 1)
                    elseif bf.low then ic.edge:SetVertexColor(1, 0.82, 0, 1)
                    else ic.edge:SetVertexColor(1, 0.15, 0.15, 1); missing = true end
                    ic:Show(); ic.edge:Show()
                else
                    ic:Hide(); ic.edge:Hide()
                end
            end
            f.canClick = (missing or false) and not rec.dead
            f:Show()
        end
    end
    for i = n + 1, #frames do frames[i]:Hide() end
    for i = (raid and #cols or 0) + 1, #colHeads do colHeads[i]:Hide() end
    if ns.ApplyMenuFont then ns.ApplyMenuFont(win) end -- ElvUI's font with the ElvUI dark skin
    win:Show()
end

function ns.PreviewFrameCount()
    local c = 0
    for _, f in ipairs(frames) do if f:IsShown() then c = c + 1 end end
    return c
end
