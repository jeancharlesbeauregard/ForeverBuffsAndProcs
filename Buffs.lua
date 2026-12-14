local ADDON, ns = ...

-- A sound from the lists can play here: a file, or a game sound kit this client has
function ns.SoundAvailable(snd)
    return snd.file ~= nil or (snd.kit ~= nil and type(SOUNDKIT) == "table" and SOUNDKIT[snd.kit] ~= nil)
end

-- Plays a sound entry (file path, FileDataID or SOUNDKIT name). False for "Blizzard sound".
function ns.PlaySoundEntry(snd)
    if not snd then return false end
    if snd.file then PlaySoundFile(snd.file, "Master") return true end
    if snd.kit and PlaySound and type(SOUNDKIT) == "table" and SOUNDKIT[snd.kit] then
        PlaySound(SOUNDKIT[snd.kit], "Master")
        return true
    end
    return false
end

-- The expiring-buff sounds the client can play (a `kit` the client lacks is left out)
function ns.AllWarnSounds()
    local list = {}
    for _, snd in ipairs(ns.WARN_SOUNDS) do
        if ns.SoundAvailable(snd) then list[#list + 1] = snd end
    end
    return list
end

-- The chosen one; the default (first line) if it was removed from Data.lua
function ns.WarnSoundChoice()
    local key = ns.db and ns.db.warn and ns.db.warn.soundKey
    local list = ns.AllWarnSounds()
    for _, snd in ipairs(list) do if snd.key == key then return snd end end
    return list[1]
end

function ns.PlayWarnSound()
    ns.PlaySoundEntry(ns.WarnSoundChoice())
end

function ns.SetWarnSound(key)
    ns.db.warn.soundKey = key
    ns.PlayWarnSound() -- preview the new choice
end

local MAX_BUTTONS = 12
local MAIN_HAND, OFF_HAND = 16, 17
local buttons = {}
local shown = 0

---------------------------------------------------------------------------
-- Weapon enchant checks (poisons and shaman imbues)
---------------------------------------------------------------------------
local IMBUE_TYPE = (Enum.ItemEnchantType and Enum.ItemEnchantType.Imbue) or 3

-- iconSet: optional { [iconFileID] = true } of icons that identify the wanted enchant
local function HasWeaponBuff(hand, iconSet)
    local invSlot = hand == "off" and OFF_HAND or MAIN_HAND
    if C_Item and C_Item.GetWeaponEnchantInfo then
        -- Forever API: lists every enchant on the weapon, so a sharpening stone
        -- doesn't get mistaken for a poison or imbue.
        local weaponSlot = hand == "off" and 1 or 0
        for _, e in ipairs(C_Item.GetWeaponEnchantInfo(weaponSlot) or {}) do
            if e.hasEnchant ~= false then
                if e.enchantType == IMBUE_TYPE then return true end
                if iconSet and e.enchantIconID and iconSet[e.enchantIconID] then return true end
            end
        end
        return false
    elseif C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo then
        return C_PaperDollInfo.GetTemporaryEnchantmentInfo(invSlot) ~= nil
    elseif GetWeaponEnchantInfo then
        local hasMain, _, _, _, hasOff = GetWeaponEnchantInfo()
        if hand == "off" then return hasOff and true or false end
        return hasMain and true or false
    end
    return true -- can't tell: don't nag
end

---------------------------------------------------------------------------
-- Warnings before buffs run out (out of combat only: buff timers are hidden in combat)
---------------------------------------------------------------------------
local function WarningsActive()
    local w = ns.db.warn
    if not w or w.enabled == false or (w.percent or 0) <= 0 then return false end
    if w.instancesOnly then
        local inInstance = IsInInstance and IsInInstance()
        if not inInstance then return false end
    end
    return true
end

-- Seconds left when a timed buff is in its warning window, else nil.
-- Window = percent of the buff's length, but never less than ns.WARN_MIN_SECONDS.
function ns.ExpiringLeft(expires, duration)
    if type(expires) ~= "number" or type(duration) ~= "number" then return nil end
    if ns.IsSecret(expires) or ns.IsSecret(duration) then return nil end
    if duration <= 0 or expires <= 0 or not WarningsActive() then return nil end
    local left = expires - GetTime()
    if left <= 0 then return nil end
    local window = math.max(duration * ns.db.warn.percent / 100, ns.WARN_MIN_SECONDS)
    if left <= window then return left end
end

function ns.FormatLeft(s)
    s = math.floor(s + 0.5)
    if s >= 60 then return ("%d:%02d"):format(math.floor(s / 60), s % 60) end
    return s .. "s"
end

-- Times of a buff on you, by name (from ns.PlayerAuraMap)
local function AuraTimes(name)
    local t = name and ns.auraTimes and ns.auraTimes[name]
    if t then return t[1], t[2] end
end

-- Weapon enchants (poisons, imbues, stones): the game gives the time left but not the full length,
-- so the longest time left seen since it was applied stands in for it.
local weaponFull = {}
-- notImbue: only enchants that aren't imbues (oils and stones: a Warlock stone sits beside them in Forever)
local function WeaponTimes(hand, notImbue)
    local ms, listed
    if C_Item and C_Item.GetWeaponEnchantInfo then
        for _, e in ipairs(C_Item.GetWeaponEnchantInfo(hand == "off" and 1 or 0) or {}) do
            listed = true
            local v = e.expiration or e.expirationTime or e.timeLeft
            if e.hasEnchant ~= false and type(v) == "number" and not ns.IsSecret(v)
                and not (notImbue and e.enchantType == IMBUE_TYPE) then ms = v break end
        end
    end
    if not ms and not (notImbue and listed) and GetWeaponEnchantInfo then
        local ok, hasMain, mainMs, _, _, hasOff, offMs = pcall(GetWeaponEnchantInfo)
        if ok then
            if hand == "off" then ms = hasOff and offMs or nil else ms = hasMain and mainMs or nil end
        end
    end
    if type(ms) ~= "number" or ns.IsSecret(ms) or ms <= 0 then weaponFull[hand] = nil return nil end
    local left = ms / 1000
    if not weaponFull[hand] or left > weaponFull[hand] then weaponFull[hand] = left end
    return GetTime() + left, weaponFull[hand]
end

-- Adds the warning fields to a need when the buff is about to run out
local function MarkExpiring(need, expires, duration, what)
    local left = ns.ExpiringLeft(expires, duration)
    if not left then return nil end
    need.expiring = { expires = expires, duration = duration, left = left }
    need.tip = (what or "This buff") .. " runs out in " .. ns.FormatLeft(left) .. "." ..
        (need.info and "" or " Click to renew it.")
    return need
end

-- Fishing poles: skip all weapon reminders while one is equipped
local FISHING_POLE_SUBCLASS = (Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole) or 20
local function HoldingFishingPole()
    local id = GetInventoryItemID("player", MAIN_HAND)
    if not id then return false end
    local name = C_Item.GetItemNameByID(id)
    if name and name:find("Fishing") then return true end
    local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(id)
    return classID == 2 and subClassID == FISHING_POLE_SUBCLASS
end
ns.HoldingFishingPole = HoldingFishingPole

local function HasOffhandWeapon()
    local id = GetInventoryItemID("player", OFF_HAND)
    if not id then return false end
    local classID = select(6, C_Item.GetItemInfoInstant(id))
    return classID == (Enum.ItemClass and Enum.ItemClass.Weapon or 2)
end

local ROMAN = { I = 1, II = 2, III = 3, IV = 4, V = 5, VI = 6, VII = 7, VIII = 8, IX = 9, X = 10 }

-- Highest-rank poison of a type in your bags: itemID or nil
local function FindPoison(poisonKey)
    local p = ns.POISONS[poisonKey]
    for i = #p.items, 1, -1 do
        if C_Item.GetItemCount(p.items[i]) > 0 then return p.items[i] end
    end
    -- Fallback: match by name, in case Forever uses new item IDs
    local base = C_Item.GetItemNameByID(p.items[1]) or p.label
    local bestID, bestRank = nil, -1
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                local name = C_Item.GetItemNameByID(info.itemID)
                if name and name:sub(1, #base) == base then
                    local rank = ROMAN[name:match("%s([IVX]+)$") or ""] or 1
                    if rank > bestRank then bestID, bestRank = info.itemID, rank end
                end
            end
        end
    end
    return bestID
end

-- First bag item whose name contains a word (e.g. "Firestone"), or nil
local function FindItemByWord(word)
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local name = info and info.itemID and C_Item.GetItemNameByID(info.itemID)
            if name and name:find(word, 1, true) then return info.itemID end
        end
    end
end

local function PoisonIcons(poisonKey)
    local set = {}
    for _, id in ipairs(ns.POISONS[poisonKey].items) do
        local icon = C_Item.GetItemIconByID(id)
        if icon then set[icon] = true end
    end
    return set
end

---------------------------------------------------------------------------
-- Evaluate one buff entry.
-- Returns nil when nothing is needed, or a table describing the button to show.
-- Second return value is a short reason, used by /fbp debug.
---------------------------------------------------------------------------
local function BestKnown(entry)
    local known = ns.known or ns.ScanSpellbook()
    local candidates = { entry.spell }
    for _, alt in ipairs(entry.alts or {}) do candidates[#candidates + 1] = alt end
    for _, id in ipairs(candidates) do
        local name = ns.SpellName(id)
        local k = name and known[name]
        if k then return { id = k.id, rank = k.rank, name = name } end
    end
end

local function Evaluate(entry, auraMap)
    local kind = entry.kind or "spell"

    if (kind == "poison" or kind == "imbue") and HoldingFishingPole() then
        return nil, "fishing pole equipped"
    end

    if kind == "poison" then
        if not ns.PoisonsLearned() then return nil, "poisons not learned yet" end
        local poisonKey = ns.db.poisons[entry.hand]
        if not poisonKey or poisonKey == "none" or not ns.POISONS[poisonKey] then return nil, "no poison selected" end
        if entry.hand == "off" and not HasOffhandWeapon() then return nil, "no off-hand weapon" end
        local slot = entry.hand == "off" and OFF_HAND or MAIN_HAND
        if not GetInventoryItemID("player", slot) then return nil, "no weapon" end
        local active = HasWeaponBuff(entry.hand, PoisonIcons(poisonKey))
        local itemID = FindPoison(poisonKey)
        local p = ns.POISONS[poisonKey]
        local need = {
            itemID = itemID or p.items[1],
            macro = itemID and ("/use item:" .. itemID .. "\n/use " .. slot) or nil,
            texture = C_Item.GetItemIconByID(itemID or p.items[1]) or 132273,
            missingItem = not itemID,
            poisonKey = poisonKey,
        }
        if active then
            local expires, duration = WeaponTimes(entry.hand)
            if itemID and MarkExpiring(need, expires, duration, "Your poison") then
                need.poisonKey = nil -- not missing: don't skip the supply counter
                return need, "poison running out (" .. ns.FormatLeft(need.expiring.left) .. " left)"
            end
            return nil, "weapon already poisoned"
        end
        return need, itemID and ("missing " .. poisonKey .. " poison") or ("missing " .. poisonKey .. " poison, none in bags")
    end

    local best = BestKnown(entry)
    if not best then return nil, "spell not known" end

    if kind == "sacrifice" then
        if not auraMap then return nil, "auras unavailable right now" end
        return ns.SacrificeNeed(best, auraMap)
    end

    if kind == "imbue" then
        if not GetInventoryItemID("player", MAIN_HAND) then return nil, "no weapon" end
        local tex = ns.SpellTexture(best.id)
        local active = HasWeaponBuff("main", tex and { [tex] = true } or nil)
        -- If Create Firestone/Spellstone makes an item first, use that item on the weapon instead
        local stoneItem = entry.stoneWord and FindItemByWord(entry.stoneWord)
        local need
        if stoneItem then
            need = {
                itemID = stoneItem,
                macro = "/use item:" .. stoneItem .. "\n/use " .. MAIN_HAND,
                texture = C_Item.GetItemIconByID(stoneItem) or tex,
            }
        else
            need = { spellID = best.id, texture = tex }
        end
        if active then
            local expires, duration = WeaponTimes("main")
            if MarkExpiring(need, expires, duration, "Your weapon enchant") then
                return need, "imbue running out (" .. ns.FormatLeft(need.expiring.left) .. " left)"
            end
            return nil, "weapon already imbued"
        end
        return need, stoneItem and "missing imbue (stone in bags)" or "missing imbue"
    end

    -- Regular self buff
    if not auraMap then return nil, "auras unavailable right now" end
    local applied = auraMap[best.name]
    if applied then
        local appliedRank = ns.ParseRank(ns.SpellSubtext(applied))
        if not appliedRank or best.rank == 0 or appliedRank >= best.rank then
            local need = { spellID = best.id, texture = ns.SpellTexture(best.id) }
            if MarkExpiring(need, AuraTimes(best.name)) then
                return need, "running out (" .. ns.FormatLeft(need.expiring.left) .. " left)"
            end
            return nil, ("active (rank %s, best known %s)"):format(tostring(appliedRank), tostring(best.rank))
        end
    end
    for _, gid in ipairs(entry.group or {}) do
        local gname = ns.SpellName(gid)
        if gname and auraMap[gname] then
            local need = { spellID = best.id, texture = ns.SpellTexture(best.id) }
            if MarkExpiring(need, AuraTimes(gname)) then
                return need, "group version running out (" .. ns.FormatLeft(need.expiring.left) .. " left)"
            end
            return nil, "group version active"
        end
    end
    return {
        spellID = best.id,
        texture = ns.SpellTexture(best.id),
        lowerRank = applied ~= nil,
    }, applied and "lower rank active" or "missing"
end

---------------------------------------------------------------------------
-- Ammo and soul shard counters (information only, not clickable)
---------------------------------------------------------------------------
local RANGED, AMMO = 18, 0
local AMMO_WEAPONS = { [2] = true, [3] = true, [18] = true } -- bows, guns, crossbows

local function ClientHasAmmoSlot()
    local ok, slot = pcall(GetInventorySlotInfo, "AmmoSlot")
    return ok and slot ~= nil
end

-- always = show the count even when there's plenty (Supplies tab "Always show counts")
local function AmmoNeed(always)
    if not ns.db.ammoEnabled then return nil, "ammo reminder off" end
    local ranged = GetInventoryItemID("player", RANGED)
    if not ranged then return nil, "no ranged weapon" end
    local _, _, _, _, icon, classID, subClassID = C_Item.GetItemInfoInstant(ranged)
    if classID ~= 2 or not AMMO_WEAPONS[subClassID] then return nil, "ranged weapon doesn't use ammo" end
    if not ClientHasAmmoSlot() then return nil, "this client has no ammo slot" end
    local weaponIcon = GetInventoryItemTexture("player", RANGED) or icon
    local ammo = GetInventoryItemID("player", AMMO)
    if not ammo then
        return { info = true, invSlot = RANGED, texture = weaponIcon, center = "No\nAmmo", critical = true }, "no ammo equipped"
    end
    local count = C_Item.GetItemCount(ammo)
    if count >= ns.db.ammoThreshold and not always then return nil, ("ammo ok (%d)"):format(count) end
    return { info = true, invSlot = AMMO, texture = weaponIcon, count = count }, ("low ammo (%d)"):format(count)
end

local SHARD_POWER = (Enum.PowerType and Enum.PowerType.SoulShards) or 7

function ns.SoulShardCount()
    local count = C_Item.GetItemCount(ns.SOUL_SHARD_ITEM)
    -- Fallback in case Forever tracks shards as a resource instead of bag items
    if count == 0 and UnitPowerMax("player", SHARD_POWER) > 0 then
        count = UnitPower("player", SHARD_POWER)
    end
    return count
end

local function ShardNeed(always)
    if ns.playerClass ~= "WARLOCK" or not ns.db.shardsEnabled then return nil, "shard reminder off" end
    local count = ns.SoulShardCount()
    if count >= ns.db.shardThreshold and not always then return nil, ("shards ok (%d)"):format(count) end
    return {
        info = true,
        itemID = ns.SOUL_SHARD_ITEM,
        texture = C_Item.GetItemIconByID(ns.SOUL_SHARD_ITEM) or 134075,
        count = count,
    }, ("low shards (%d)"):format(count)
end

-- Rogues learn poisons later on. Known if the Poisons skill is in the spellbook,
-- or (in case Forever handles it differently) once the rogue reaches level 20.
local POISONS_SKILL = 2842
function ns.PoisonsLearned()
    local name = ns.SpellName(POISONS_SKILL)
    if name and ns.known and ns.known[name] then return true end
    if IsPlayerSpell and IsPlayerSpell(POISONS_SKILL) then return true end
    return UnitLevel("player") >= 20
end

-- Total poison of one type in your bags (all ranks)
function ns.PoisonSupply(poisonKey)
    local p = ns.POISONS[poisonKey]
    local total = 0
    for _, id in ipairs(p.items) do total = total + C_Item.GetItemCount(id) end
    if total > 0 then return total end
    -- Fallback by name, in case Forever uses new item IDs
    local base = C_Item.GetItemNameByID(p.items[1]) or p.label
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local name = info and info.itemID and C_Item.GetItemNameByID(info.itemID)
            if name and name:sub(1, #base) == base then total = total + (info.stackCount or 1) end
        end
    end
    return total
end

-- One low-supply icon per selected poison type (skips types already shown as "none in bags")
local function PoisonSupplyNeeds(alreadyMissing, always)
    if ns.playerClass ~= "ROGUE" or not ns.db.poisonSupplyEnabled or not ns.PoisonsLearned() then return {} end
    local needs, seen = {}, {}
    for _, hand in ipairs({ "main", "off" }) do
        local key = ns.db.poisons[hand]
        if key and key ~= "none" and ns.POISONS[key] and not seen[key] and not alreadyMissing[key] then
            seen[key] = true
            if hand ~= "off" or HasOffhandWeapon() then
                local count = ns.PoisonSupply(key)
                if count < ns.db.poisonThreshold or always then
                    local best = FindPoison(key) or ns.POISONS[key].items[1]
                    needs[#needs + 1] = {
                        info = true,
                        itemID = best,
                        texture = C_Item.GetItemIconByID(best) or 132273,
                        count = count,
                    }
                end
            end
        end
    end
    return needs
end

---------------------------------------------------------------------------
-- General reminders (all classes): food buff and sleeping bag
---------------------------------------------------------------------------
local function HasAuraNamed(auraMap, ...)
    for i = 1, select("#", ...) do
        local wanted = select(i, ...)
        if wanted then
            wanted = wanted:lower():gsub("[%s%-]", "")
            for name in pairs(auraMap) do
                if name:lower():gsub("[%s%-]", "") == wanted then return true end
            end
        end
    end
    return false
end

-- The aura's real name in auraMap matching any of the names (spaces, hyphens and case ignored)
local function AuraKey(auraMap, names)
    for _, wanted in ipairs(names) do
        local w = wanted:lower():gsub("[%s%-]", "")
        for name in pairs(auraMap) do
            if (name:lower():gsub("[%s%-]", "")) == w then return name end
        end
    end
end

---------------------------------------------------------------------------
-- Skyborne racials: cast at a ley line / elemental convergence for the 1-hour buff
---------------------------------------------------------------------------

-- Is this character a Skyborne? (1.8.3: the reminder and its sound are for Skyborne only)
-- By the race's name or file name, ignoring case, spaces and hyphens: Blizzard calls them "High Order
-- Skyborne" (Alliance) and "Windshaper Skyborne" (Horde), and the game may report only "High Order"
-- or "Windshaper" (1.8.4 fix: only "Skyborne" was accepted, which may have hidden the reminder from
-- a High Order Skyborne). Knowing one of the Skyborne racials counts too: no other race learns them.
ns.SKYBORNE_RACES = { "skyborne", "highorder", "windshaper" }
function ns.IsSkyborne()
    if UnitRace then
        local ok, name, file = pcall(UnitRace, "player")
        if ok then
            for _, v in ipairs({ name, file }) do
                if type(v) == "string" and not ns.IsSecret(v) then
                    local squashed = v:lower():gsub("[%s%-]", "")
                    for _, r in ipairs(ns.SKYBORNE_RACES) do
                        if squashed:find(r, 1, true) then return true end
                    end
                end
            end
        end
    end
    local known = ns.known or ns.ScanSpellbook()
    for _, e in ipairs(ns.SKYBORNE) do
        for _, n in ipairs(e.spells) do if known[n] then return true end end
        for _, id in ipairs(e.ids or {}) do if IsPlayerSpell and IsPlayerSpell(id) then return true end end
    end
    return false
end

-- The arrival sound picked on Buffs > Racials (falls back to the first sound if it was removed)
function ns.SkyborneSoundChoice()
    local key = ns.db and ns.db.skyborne and ns.db.skyborne.soundKey
    local list = ns.AllWarnSounds()
    for _, snd in ipairs(list) do if snd.key == key then return snd end end
    return list[1]
end

function ns.PlaySkyborneSound()
    if not ns.IsSkyborne() then return false end
    return ns.PlaySoundEntry(ns.SkyborneSoundChoice())
end

-- Skyborne racials (1.8.4, simplified): an icon while the 1-hour buff (Attuned / Charged) is missing,
-- anywhere. Click it on a leyline / convergence. The addon can't tell where those are (Forever gives
-- no buff there, and spotting the "Leyline" object didn't work in game), so finding the spot and
-- the "top up" timing were removed. Sound: once when the buff runs out (not at login).
local hadBuff = {} -- [entry key] = true while the buff was seen on you this session
local function SkyborneNeeds(auraMap)
    local needs, why = {}, {}
    local s = ns.db.skyborne
    local skyborne = ns.IsSkyborne()
    local known = ns.known or ns.ScanSpellbook()
    for _, e in ipairs(ns.SKYBORNE) do
        local spell
        for _, n in ipairs(e.spells) do if known[n] then spell = known[n] break end end
        if not spell then -- by spell ID too
            for _, id in ipairs(e.ids or {}) do
                if IsPlayerSpell and IsPlayerSpell(id) then spell = { id = id } break end
            end
        end
        local reason
        if not s.enabled then
            reason = "off"
        elseif not skyborne then
            local _, race = pcall(UnitRace or function() end, "player")
            reason = "not Skyborne (race: " .. tostring(race) .. ")"
        elseif not spell then
            reason = "racial not known"
        else
            local buff = AuraKey(auraMap, e.buffs)
            if buff then
                local t = ns.auraTimes and ns.auraTimes[buff]
                local left = t and type(t[1]) == "number" and not ns.IsSecret(t[1]) and t[1] > 0 and (t[1] - GetTime()) or nil
                reason = buff .. " " .. (left and (ns.FormatLeft(left) .. " left") or "active")
                hadBuff[e.key] = true
            else
                local name = ns.SpellName(spell.id) or e.spells[1]
                needs[#needs + 1] = { spellID = spell.id, texture = ns.SpellTexture(spell.id), key = "skyborne_" .. e.key,
                    tip = e.buffs[1] .. " is missing. Click on " .. e.where .. " to cast " .. name .. " for " .. e.what:gsub("^[^:]+: ", "") .. "."
                        .. (e.dismounts and "\nCasting dismounts you." or "") }
                reason = "SHOW (" .. e.buffs[1] .. " missing)"
                if hadBuff[e.key] then
                    hadBuff[e.key] = nil
                    if s.sound then ns.PlaySkyborneSound() end
                end
            end
        end
        why[#why + 1] = e.key .. " - " .. reason
    end
    return needs, why
end

function ns.DescribeSkyborne()
    local map = ns.PlayerAuraMap()
    if not map then return { "skyborne: auras hidden right now" } end
    local names = {}
    for n in pairs(map) do names[#names + 1] = n end
    table.sort(names)
    local _, why = SkyborneNeeds(map)
    local lines = { "buffs on you: " .. (#names > 0 and table.concat(names, ", ") or "none") }
    for _, w in ipairs(why) do lines[#lines + 1] = "skyborne " .. w end
    return lines
end

---------------------------------------------------------------------------
-- Flasks, elixirs and buff potions (Consumables tab, ns.CONSUMABLE_SLOTS)
---------------------------------------------------------------------------
local function InDungeonOrRaid()
    if not IsInInstance then return false end
    local inInstance, kind = IsInInstance()
    return inInstance and (kind == "party" or kind == "raid") or false
end

-- Any temporary enchant on a weapon but an imbue (oil, stone, poison) covers an oil or stone slot (1.8.4).
-- Imbues (Firestone, Spellstone, Shaman imbues) sit beside an oil in Forever, so they don't count.
local function HasWeaponEnchantAny(hand)
    if C_Item and C_Item.GetWeaponEnchantInfo then
        -- Imbues don't count: in Forever a Firestone or Spellstone (an imbue) goes on beside an oil or stone
        for _, e in ipairs(C_Item.GetWeaponEnchantInfo(hand == "off" and 1 or 0) or {}) do
            if e.hasEnchant ~= false and e.enchantType ~= IMBUE_TYPE then return true end
        end
        return false
    elseif GetWeaponEnchantInfo then
        local ok, hasMain, _, _, _, hasOff = pcall(GetWeaponEnchantInfo)
        if not ok then return true end
        if hand == "off" then return hasOff and true or false end
        return hasMain and true or false
    end
    return true -- can't tell: don't nag
end

-- An oil or stone reminder: the picker's item, then applied to that hand (/use 16 or /use 17)
local function WeaponConsumable(slot, need, hand)
    need = ns.ConsumableNeed("slot_" .. slot.key, need)
    if need.macro then
        need.macro = need.macro .. "\n/use " .. (hand == "off" and OFF_HAND or MAIN_HAND)
        need.tip = need.tip:gsub("Click to use it%.", "Click to put it on your " .. (hand == "off" and "off" or "main") .. " hand.")
    end
    return need
end

-- Does the off hand hold a weapon? (not a shield or an off-hand item; item class 2 = weapon)
local function OffHandIsWeapon()
    local id = GetInventoryItemID("player", OFF_HAND)
    if not id then return false end
    local ok, _, _, _, _, _, classID = pcall(C_Item.GetItemInfoInstant, id)
    return ok and classID == 2
end

local function ConsumableSlotNeeds(auraMap)
    local c = ns.db.consumables
    local needs, why = {}, {}
    if not c.enabled then return needs, { "consumables: off" } end
    local here = c.openWorld or InDungeonOrRaid()
    for _, slot in ipairs(ns.CONSUMABLE_SLOTS) do
        local reason
        if not c.slots[slot.key] then
            reason = "off"
        elseif not here then
            reason = "not in a dungeon or raid"
        else
            local active
            local need = { key = "slot_" .. slot.key, texture = C_Item.GetItemIconByID(slot.items[1]) or 134400 }
            if slot.weapon then
                -- an oil or stone: any temporary enchant on a weapon covers it (one per weapon). The main
                -- hand, and the off hand when it holds a weapon (1.8.4): an icon per hand that needs it.
                if not GetInventoryItemID("player", MAIN_HAND) then
                    reason = "no main-hand weapon"
                elseif HoldingFishingPole() then
                    reason = "fishing pole"
                else
                    local parts = {}
                    for _, hand in ipairs({ "main", "off" }) do
                        if hand == "main" or OffHandIsWeapon() then
                            local where = hand == "main" and "main hand" or "off hand"
                            local hneed = { key = "slot_" .. slot.key .. (hand == "off" and "_off" or ""), texture = need.texture }
                            if HasWeaponEnchantAny(hand) then
                                local expires, duration = WeaponTimes(hand, true)
                                if expires and MarkExpiring(hneed, expires, duration, "Your weapon enchant") then
                                    hneed.tip = "Your " .. where .. " enchant runs out in " .. ns.FormatLeft(hneed.expiring.left) .. "."
                                    needs[#needs + 1] = WeaponConsumable(slot, hneed, hand)
                                    parts[#parts + 1] = where .. " running out (" .. ns.FormatLeft(hneed.expiring.left) .. " left)"
                                else
                                    parts[#parts + 1] = where .. " active"
                                end
                            else
                                hneed.tip = "No " .. slot.noun .. " on your " .. where .. "."
                                needs[#needs + 1] = WeaponConsumable(slot, hneed, hand)
                                parts[#parts + 1] = where .. " missing"
                            end
                        end
                    end
                    reason = table.concat(parts, ", ")
                end
            else
            for _, id in ipairs(slot.items) do
                local b = ns.ItemBuffName(id)
                if b and auraMap[b] then active = b break end
            end
            if active then
                local t = ns.auraTimes and ns.auraTimes[active]
                if t and MarkExpiring(need, t[1], t[2], active) then
                    need.tip = active .. " runs out in " .. ns.FormatLeft(need.expiring.left) .. "."
                    needs[#needs + 1] = ns.ConsumableNeed("slot_" .. slot.key, need)
                    reason = "running out (" .. active .. ", " .. ns.FormatLeft(need.expiring.left) .. " left)"
                else
                    reason = "active (" .. active .. ")"
                end
            else
                need.tip = "No " .. slot.label:lower() .. " buff."
                needs[#needs + 1] = ns.ConsumableNeed("slot_" .. slot.key, need)
                reason = "missing"
            end
            end
        end
        why[#why + 1] = slot.key .. " - " .. reason
    end
    -- Added by item ID (1.8.4): a buff item or a weapon item, no picker (just that item)
    for _, cst in ipairs(ns.CustomConsumables()) do
        local name = C_Item.GetItemNameByID(cst.id) or ("item " .. cst.id)
        local key = "custom_" .. cst.id
        local function Need(tip, hand)
            local count = C_Item.GetItemCount(cst.id)
            local n = { key = key .. (hand == "off" and "_off" or ""), texture = C_Item.GetItemIconByID(cst.id) or 134400, tip = tip }
            if count > 0 then
                n.itemID, n.count = cst.id, count
                n.macro = "/use item:" .. cst.id .. (hand and ("\n/use " .. (hand == "off" and OFF_HAND or MAIN_HAND)) or "")
                n.tip = tip .. (hand and ("\nClick to put it on your " .. hand .. " hand.") or "\nClick to use it.")
            else
                n.info, n.missingItem = true, true
                n.tip = tip .. "\nNo " .. name .. " in your bags."
            end
            return n
        end
        local reason
        if not here then
            reason = "not in a dungeon or raid"
        elseif cst.weapon then
            if not GetInventoryItemID("player", MAIN_HAND) then
                reason = "no main-hand weapon"
            elseif HoldingFishingPole() then
                reason = "fishing pole"
            else
                local parts = {}
                for _, hand in ipairs({ "main", "off" }) do
                    if hand == "main" or OffHandIsWeapon() then
                        local where = hand .. " hand"
                        if HasWeaponEnchantAny(hand) then
                            local probe = {}
                            local expires, duration = WeaponTimes(hand, true)
                            if expires and MarkExpiring(probe, expires, duration, "Your weapon enchant") then
                                local n = Need("Your " .. where .. " enchant runs out in " .. ns.FormatLeft(probe.expiring.left) .. ".", hand)
                                n.expiring = probe.expiring
                                needs[#needs + 1] = n
                                parts[#parts + 1] = where .. " running out"
                            else
                                parts[#parts + 1] = where .. " active"
                            end
                        else
                            needs[#needs + 1] = Need("No " .. name .. " on your " .. where .. ".", hand)
                            parts[#parts + 1] = where .. " missing"
                        end
                    end
                end
                reason = table.concat(parts, ", ")
            end
        else
            local buff = ns.ItemBuffName(cst.id)
            if not buff then
                reason = "its buff isn't known yet (item details loading)"
            elseif auraMap[buff] then
                local t = ns.auraTimes and ns.auraTimes[buff]
                local probe = {}
                if t and MarkExpiring(probe, t[1], t[2], buff) then
                    local n = Need(buff .. " runs out in " .. ns.FormatLeft(probe.expiring.left) .. ".")
                    n.expiring = probe.expiring
                    needs[#needs + 1] = n
                    reason = "running out (" .. buff .. ")"
                else
                    reason = "active (" .. buff .. ")"
                end
            else
                needs[#needs + 1] = Need("No " .. buff .. " buff (" .. name .. ").")
                reason = "missing (" .. buff .. ")"
            end
        end
        why[#why + 1] = "added " .. cst.id .. " (" .. name .. (cst.weapon and ", weapon" or "") .. ") - " .. reason
    end
    return needs, why
end

function ns.DescribeConsumables()
    local map = ns.PlayerAuraMap()
    if not map then return { "consumables: auras hidden right now" } end
    local _, why = ConsumableSlotNeeds(map)
    local lines = {}
    for i, w in ipairs(why) do lines[i] = "consumable " .. w end
    return lines
end

local function FoodNeed(auraMap)
    if not ns.db.general.food then return nil, "food reminder off" end
    -- on the Consumables tab since 1.8.3, so its master switch covers food too
    if ns.db.consumables and ns.db.consumables.enabled == false then return nil, "consumables off" end
    if ns.db.general.foodInstancesOnly and not InDungeonOrRaid() then return nil, "only in dungeons and raids" end
    if not auraMap then return nil, "auras unavailable" end
    local name = ns.SpellName(ns.WELL_FED_SPELL)
    local active = HasAuraNamed(auraMap, name, "Well Fed")
    local t = (ns.auraTimes and (ns.auraTimes[name or ""] or ns.auraTimes["Well Fed"]))
        or (ns.auraIconTimes and ns.auraIconTimes[ns.WELL_FED_ICON])
    -- Left-click eats your chosen buff food, right-click picks another (Consumables.lua)
    if active or (ns.auraIcons and ns.auraIcons[ns.WELL_FED_ICON]) then
        local need = { texture = ns.FOOD_REMINDER_ICON }
        if t and MarkExpiring(need, t[1], t[2], "Well Fed") then
            need.tip = "Well Fed runs out in " .. ns.FormatLeft(need.expiring.left) .. "."
            return ns.ConsumableNeed("food", need), "Well Fed running out (" .. ns.FormatLeft(need.expiring.left) .. " left)"
        end
        return nil, "Well Fed active"
    end
    return ns.ConsumableNeed("food", { texture = ns.FOOD_REMINDER_ICON, tip = "Missing food buff (Well Fed)." }), "missing food buff"
end

local function RestedNeed(auraMap)
    local g = ns.db.general
    if not g.rested then return nil, "sleeping bag reminder off" end
    if g.restedHideMax then
        local maxLevel = (GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion()) or MAX_PLAYER_LEVEL or 60
        if UnitLevel("player") >= maxLevel then return nil, "max level" end
    end
    if not auraMap then return nil, "auras unavailable" end
    -- Forever spells it "Well-Rested": match ignoring spaces, hyphens and case, and use that exact name for its timer
    local restedName = AuraKey(auraMap, ns.WELL_RESTED_NAMES)
    local active = restedName ~= nil
    local bag = FindItemByWord(ns.SLEEPING_BAG_WORD)
    if not bag then return nil, active and "Well Rested active" or "no sleeping bag in bags" end
    local need = {
        itemID = bag,
        -- [@player]: the bag is placed at your feet, no targeting circle to click
        macro = "/use [@player] item:" .. bag,
        texture = C_Item.GetItemIconByID(bag) or ns.RESTED_REMINDER_ICON,
        tip = "Missing Well Rested. Click to unroll your sleeping bag at your feet.",
    }
    if active then
        local t = ns.auraTimes and ns.auraTimes[restedName]
        if t and MarkExpiring(need, t[1], t[2], "Well Rested") then
            return need, "Well Rested running out (" .. ns.FormatLeft(need.expiring.left) .. " left)"
        end
        return nil, "Well Rested active"
    end
    return need, "missing Well Rested"
end

---------------------------------------------------------------------------
-- Demonic Sacrifice (Warlock talent). The buff lasts 2 hours and depends on the demon:
-- Burning Shadow (Imp), Fel Energy (Voidwalker), Touch of Fire (Succubus), Fel Stamina (Felhunter).
-- Shown while it's missing or running out. Step 1: the icon is the demon to summon, click summons it.
-- Step 2: with one of those four demons out, the icon is Demonic Sacrifice, click sacrifices it.
-- The buff is back: gone. The demon to summon: the last one sacrificed (chars[...].sacrifice.demon,
-- kept across logouts), else the demon button's last one, else the Imp.
---------------------------------------------------------------------------
local function SacrificeRecord()
    local chars = ns.root.chars
    chars[ns.charKey] = chars[ns.charKey] or {}
    local c = chars[ns.charKey]
    c.sacrifice = c.sacrifice or {}
    return c.sacrifice
end

local function SacrificeByDemon(key)
    for _, s in ipairs(ns.SACRIFICE_BUFFS) do if s.demon == key then return s end end
end

-- The pet out now, if it's one of the four demons
local function SacrificablePet()
    if not UnitExists("pet") or (UnitIsDead and UnitIsDead("pet")) then return nil end
    local family = UnitCreatureFamily and UnitCreatureFamily("pet")
    if ns.IsSecret(family) then return nil end
    for _, s in ipairs(ns.SACRIFICE_BUFFS) do if s.family == family then return s end end
end

-- The button for the next step towards buff s
local function SacrificeStep(best, s)
    local pet = SacrificablePet()
    if pet then
        return { spellID = best.id, texture = ns.SpellTexture(best.id), sacrificeStep = "sacrifice",
            tip = "Click to sacrifice your " .. pet.family .. " for " .. pet.buff .. "." }, "sacrifice your " .. pet.family
    end
    local demon
    for _, d in ipairs(ns.DEMONS) do if d.key == s.demon then demon = d end end
    local name = demon and ns.SpellName(demon.spell)
    local known = name and (ns.known or ns.ScanSpellbook())[name]
    if not known then return nil, "can't summon the " .. s.family end
    return { spellID = known.id, texture = ns.SpellTexture(known.id), sacrificeStep = "summon",
        tip = "Click to summon your " .. s.family .. ", then click again to sacrifice it for " .. s.buff .. "." },
        "summon your " .. s.family
end

function ns.SacrificeNeed(best, auraMap)
    local rec = SacrificeRecord()
    rec.ends, rec.left, rec.pending = nil, nil, nil -- 1.7.x test builds
    for _, s in ipairs(ns.SACRIFICE_BUFFS) do
        local key = AuraKey(auraMap, { s.buff })
        if key then
            rec.demon = s.demon
            local t = ns.auraTimes and ns.auraTimes[key]
            local expires = t and t[1]
            local duration = t and ((type(t[2]) == "number" and t[2] > 0) and t[2] or ns.SACRIFICE_DURATION)
            local probe = {}
            if expires and MarkExpiring(probe, expires, duration, s.buff) then
                local need, why = SacrificeStep(best, s)
                if not need then return nil, s.buff .. " running out, " .. why end
                need.expiring = probe.expiring
                need.tip = s.buff .. " runs out in " .. ns.FormatLeft(probe.expiring.left) .. ". " .. need.tip
                return need, s.buff .. " running out (" .. ns.FormatLeft(probe.expiring.left) .. " left): " .. why
            end
            return nil, s.buff .. " active"
        end
    end
    -- Missing: the last demon sacrificed, else the demon button's, else the Imp
    local s = (rec.demon and SacrificeByDemon(rec.demon))
        or (ns.db.demon and ns.db.demon.last and SacrificeByDemon(ns.db.demon.last))
        or SacrificeByDemon("imp")
    local need, why = SacrificeStep(best, s)
    if not need then return nil, "no sacrifice buff, " .. why end
    need.tip = "No Demonic Sacrifice buff. " .. need.tip
    return need, "no sacrifice buff: " .. why
end

---------------------------------------------------------------------------
-- Miscellaneous item buffs (ns.MISC_ITEMS): Arcane Censer's Magical Awareness and the like.
-- Only while the item is in your bags; the click uses it.
---------------------------------------------------------------------------
function ns.MiscEnabled(e)
    local v = ns.db.misc and ns.db.misc[e.key]
    if v == nil then return e.on and true or false end
    return v and true or false
end

local function MiscNeeds(auraMap)
    local needs, why = {}, {}
    for _, e in ipairs(ns.MISC_ITEMS or {}) do
        local item, reason
        for _, id in ipairs(e.items) do
            if C_Item.GetItemCount(id) > 0 then item = id break end
        end
        local label = e.buffs[1]
        if not ns.MiscEnabled(e) then
            reason = "off"
        elseif not item then
            reason = "not in bags"
        elseif not auraMap then
            reason = "auras unavailable"
        else
            local names = {}
            for _, n in ipairs(e.buffs) do names[#names + 1] = n end
            local spellName = ns.ItemBuffName and ns.ItemBuffName(item)
            if spellName then names[#names + 1] = spellName end
            local active = AuraKey(auraMap, names)
            local need = {
                key = "misc_" .. e.key,
                itemID = item,
                macro = "/use item:" .. item,
                texture = C_Item.GetItemIconByID(item) or ns.MISC_ICON,
                tip = "Missing " .. label .. ". Click to use your " .. (C_Item.GetItemNameByID(item) or "item") .. ".",
            }
            if active then
                local t = ns.auraTimes and ns.auraTimes[active]
                local length = t and ((type(t[2]) == "number" and t[2] > 0) and t[2] or e.duration)
                if t and length and MarkExpiring(need, t[1], length, label) then
                    needs[#needs + 1] = need
                    reason = label .. " running out (" .. ns.FormatLeft(need.expiring.left) .. " left)"
                else
                    reason = label .. " active"
                end
            else
                needs[#needs + 1] = need
                reason = "missing " .. label
            end
        end
        why[#why + 1] = e.key .. ": " .. reason
    end
    return needs, table.concat(why, "; ")
end

function ns.DescribeMisc()
    local _, reason = MiscNeeds(ns.PlayerAuraMap())
    return reason ~= "" and reason or "none"
end

---------------------------------------------------------------------------
-- Find Herbs / Find Minerals. Forever allows only one of them at a time, so with
-- both professions one active is enough: both show only when neither is on.
---------------------------------------------------------------------------
local function TrackingActive(spellID, auraMap)
    local name = ns.SpellName(spellID)
    if C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetTrackingInfo then
        for i = 1, C_Minimap.GetNumTrackingTypes() do
            local info = C_Minimap.GetTrackingInfo(i)
            if info and (info.spellID == spellID or (name and info.name == name)) then
                return info.active and true or false
            end
        end
    end
    if GetTrackingTexture then -- older API: the one active tracking's icon
        local tex = GetTrackingTexture()
        if tex and tex == ns.SpellTexture(spellID) then return true end
    end
    return auraMap ~= nil and name ~= nil and auraMap[name] ~= nil
end

local function KnowsSpell(spellID)
    local name = ns.SpellName(spellID)
    if name and ns.known and ns.known[name] then return true end
    return IsPlayerSpell and IsPlayerSpell(spellID) or false
end

local function TrackingNeeds(auraMap)
    if not ns.db.general.gatherTracking then return {}, "tracking reminder off" end
    local known = {}
    for _, id in ipairs(ns.GATHER_TRACKING) do
        if KnowsSpell(id) then
            if TrackingActive(id, auraMap) then return {}, ns.SpellName(id) .. " active" end
            known[#known + 1] = id
        end
    end
    local needs = {}
    for _, id in ipairs(known) do
        needs[#needs + 1] = { spellID = id, texture = ns.SpellTexture(id) }
    end
    return needs, #known == 0 and "no gathering tracking known" or "tracking off"
end

function ns.DescribeTracking()
    local _, reason = TrackingNeeds(ns.PlayerAuraMap())
    return reason
end

function ns.DescribeGeneral()
    local map = ns.PlayerAuraMap()
    local _, food = FoodNeed(map)
    local _, rested = RestedNeed(map)
    return food, rested
end

-- Counters shown in the reagent cluster (Reagents.lua)
ns.AmmoNeed, ns.ShardNeed, ns.PoisonSupplyNeeds = AmmoNeed, ShardNeed, PoisonSupplyNeeds

function ns.DescribeInfo()
    local _, ammo = AmmoNeed()
    local _, shards = ShardNeed()
    return ammo, shards, HoldingFishingPole()
end

function ns.DescribeBuff(entry)
    local ok, need, reason = pcall(Evaluate, entry, ns.PlayerAuraMap())
    if not ok then return "error: " .. tostring(need) end
    return (need and "SHOW - " or "hide - ") .. tostring(reason)
end

---------------------------------------------------------------------------
-- Buttons
---------------------------------------------------------------------------
local function OnEnter(self)
    if not ns.db.tooltips then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if self.invSlot then
        GameTooltip:SetInventoryItem("player", self.invSlot)
    elseif self.spellID then
        GameTooltip:SetSpellByID(self.spellID)
    elseif self.itemID then
        GameTooltip:SetItemByID(self.itemID)
    end
    if self.tip then
        if not (self.invSlot or self.spellID or self.itemID) then
            GameTooltip:SetText(self.tip, 1, 1, 1)
        else
            for line in self.tip:gmatch("[^\n]+") do GameTooltip:AddLine(line, 0.3, 1, 0.3) end
        end
    elseif self.info then
        -- counters only, no click action
    elseif self.missingItem then
        GameTooltip:AddLine("None in your bags.", 1, 0.3, 0.3)
    elseif self.lowerRank then
        GameTooltip:AddLine("A lower rank is active. Click to upgrade.", 0.3, 1, 0.3)
    else
        GameTooltip:AddLine("Missing. Click to apply.", 0.3, 1, 0.3)
    end
    GameTooltip:Show()
end

-- Shared with the trinket reminders (Trinkets.lua): same look, tooltip and click handling
-- insecure = plain button (the reagent counters): never clicked, so it can show and hide in combat
function ns.CreateReminderButton(name, parent, insecure)
    local b = CreateFrame("Button", name, parent, (not insecure) and "SecureActionButtonTemplate" or nil)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.border = b:CreateTexture(nil, "OVERLAY")
    b.border:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    b.border:SetBlendMode("ADD")
    b.border:SetVertexColor(1, 0.25, 0.25, 0.8)
    b.border:SetPoint("TOPLEFT", -10, 10)
    b.border:SetPoint("BOTTOMRIGHT", 10, -10)
    b.label = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.label:SetPoint("BOTTOM", 0, 2)
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b.center = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.center:SetPoint("CENTER")
    b.center:SetTextColor(1, 0.2, 0.2)
    -- Running out: a yellow pulsing border (both styles) and the game's own countdown sweep
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints()
    b.cd:SetReverse(true) -- the bright part is the time left
    b.cd:SetDrawEdge(false)
    b.cd:SetHideCountdownNumbers(false)
    b.cd:Hide()
    b.warn = b:CreateTexture(nil, "OVERLAY")
    b.warn:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    b.warn:SetBlendMode("ADD")
    b.warn:SetVertexColor(1, 0.85, 0.1, 1)
    b.warn:SetPoint("TOPLEFT", -10, 10)
    b.warn:SetPoint("BOTTOMRIGHT", 10, -10)
    b.warn:Hide()
    b.warnAnim = b.warn:CreateAnimationGroup()
    b.warnAnim:SetLooping("BOUNCE")
    local fade = b.warnAnim:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.25)
    fade:SetDuration(0.6)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnEnter", OnEnter)
    b:SetScript("OnLeave", GameTooltip_Hide)
    -- Group buffs preview: no real target, so the click only pretends (marks the fake players)
    b:HookScript("OnClick", function(self, button, down)
        if down or InCombatLockdown() then return end
        if self.picker and button == "RightButton" then
            ns.OpenConsumablePicker(self, self.picker) -- choose which food (or elixir...) the click uses
        elseif self.simClick then
            self.simClick()
        end
    end)
    b:Hide()
    return b
end

function ns.InitBuffs()
    for i = 1, MAX_BUTTONS do buttons[i] = ns.CreateReminderButton("ForeverBuffsAndProcsBuffButton" .. i, ns.buffAnchor) end
    ns.buffButtons = buttons
    ns.UpdateVisibilityDriver()
    C_Timer.NewTicker(3, function()
        -- Temporary weapon enchants expire without an event, so check now and then
        if ns.db and not InCombatLockdown() then ns.UpdateBuffs() end
    end)
end

function ns.UpdateVisibilityDriver()
    ns.RunOutOfCombat("driver", function()
        -- [@player,dead]: a bare [dead] would test your target, not you
        local cond = ns.db.hideMounted and "[combat][@player,dead][mounted] hide; show" or "[combat][@player,dead] hide; show"
        UnregisterStateDriver(ns.buffAnchor, "visibility")
        RegisterStateDriver(ns.buffAnchor, "visibility", cond)
    end)
end

local previews = {}

-- Icons of your enabled buffs, shown while unlocked if no real reminder is up
local function PreviewTextures()
    local list = {}
    for _, entry in ipairs(ns.BUFFS[ns.playerClass] or {}) do
        if #list >= 4 then break end
        if ns.IsBuffEnabled(ns.playerClass, entry.key) then
            local tex
            if entry.kind == "poison" then
                local key = ns.db.poisons[entry.hand]
                tex = key and ns.POISONS[key] and C_Item.GetItemIconByID(ns.POISONS[key].items[1])
            else
                tex = ns.SpellTexture(entry.spell)
            end
            if tex then list[#list + 1] = tex end
        end
    end
    if #list == 0 then list[1] = 134400 end
    return list
end

function ns.UpdateBuffPreview()
    for _, t in ipairs(previews) do t:Hide() end
    if not ns.unlocked or shown > 0 or not ns.db then return end
    local size, gap, grow = ns.IconSize("buffs"), ns.db.spacing, ns.Grow("buffs")
    local list = PreviewTextures()
    for i, tex in ipairs(list) do
        local t = previews[i]
        if not t then
            t = ns.buffAnchor:CreateTexture(nil, "ARTWORK")
            previews[i] = t
        end
        t:SetTexture(tex)
        t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        t:SetSize(size, size)
        t:ClearAllPoints()
        t:SetPoint("CENTER", ns.buffAnchor, "CENTER", ns.ClusterOffset(i, #list, size, gap, grow))
        t:SetAlpha(0.8)
        t:Show()
    end
end

function ns.LayoutBuffs()
    if InCombatLockdown() then return end
    local size, gap, grow = ns.IconSize("buffs"), ns.db.spacing, ns.Grow("buffs")
    local count = shown
    if count == 0 and ns.unlocked then count = #PreviewTextures() end
    count = math.max(count, 1)
    ns.buffAnchor:SetSize(ns.ClusterDims(count, size, gap, grow))
    for i, b in ipairs(buttons) do
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint("CENTER", ns.buffAnchor, "CENTER", ns.ClusterOffset(i, count, size, gap, grow))
    end
end

-- A wide gold glow that pulses: hard to miss. The profession cooldown button and, since 1.8.4,
-- reminders with need.readyGlow (the Soulstone when it's off cooldown).
function ns.AddReadyGlow(b)
    local g = CreateFrame("Frame", nil, b)
    g:SetAllPoints()
    g:SetFrameLevel((b:GetFrameLevel() or 1) + 3)
    local outer = g:CreateTexture(nil, "OVERLAY")
    outer:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    outer:SetBlendMode("ADD")
    outer:SetVertexColor(1, 0.78, 0.1, 1)
    outer:SetPoint("TOPLEFT", -18, 18)
    outer:SetPoint("BOTTOMRIGHT", 18, -18)
    local inner = g:CreateTexture(nil, "OVERLAY")
    inner:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    inner:SetBlendMode("ADD")
    inner:SetVertexColor(1, 1, 0.55, 1)
    inner:SetPoint("TOPLEFT", -9, 9)
    inner:SetPoint("BOTTOMRIGHT", 9, -9)
    g:Hide()
    local anim = g:CreateAnimationGroup()
    anim:SetLooping("BOUNCE")
    local fade = anim:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.15)
    fade:SetDuration(0.5)
    b.readyGlow, b.readyAnim = g, anim
end

function ns.ApplyReminderButton(b, need)
    b.spellID, b.itemID = need.spellID, need.itemID
    b.lowerRank, b.missingItem = need.lowerRank, need.missingItem
    b.info, b.invSlot, b.tip = need.info, need.invSlot, need.tip
    b.simClick = need.simClick
    b.picker = need.picker
    -- With a picker, right-click only opens it (no secure action on the right button)
    b:SetAttribute("type2", need.picker and "none" or nil)
    if need.info or need.simClick then
        b:SetAttribute("type", nil) -- counters only: clicking does nothing
        b:SetAttribute("spell", nil)
        b:SetAttribute("macrotext", nil)
    elseif need.macro then
        b:SetAttribute("type", "macro")
        b:SetAttribute("macrotext", need.macro)
        b:SetAttribute("spell", nil)
    elseif need.spellID or need.spell then
        b:SetAttribute("type", "spell")
        b:SetAttribute("spell", need.spell or need.spellID) -- need.spell: cast by name (profession crafts)
        b:SetAttribute("unit", need.unit or "player") -- a party member for group buffs
        b:SetAttribute("macrotext", nil)
    else
        b:SetAttribute("type", nil)
    end
    b.icon:SetTexture(need.texture or 134400)
    b.icon:SetDesaturated(need.missingItem and true or false)
    b.label:SetText(need.label or (need.lowerRank and "|cff55ff55rank|r") or "")
    if need.count then
        b.count:SetText(need.count)
        if need.count == 0 then b.count:SetTextColor(1, 0.2, 0.2) else b.count:SetTextColor(1, 0.82, 0) end
    else
        b.count:SetText("")
    end
    b.center:SetText(need.center or "")
    local e = need.expiring
    local c = need.cooldown -- { start, duration }: waiting on a cooldown (1.8.4: the Soulstone)
    if e then
        b.cd:SetReverse(true) -- the bright part is the time left
        b.cd:SetCooldown(e.expires - e.duration, e.duration)
        b.cd:Show()
        b.warn:Show()
        b.warnAnim:Play()
        b.border:SetAlpha(0) -- not missing: no red glow
    elseif c then
        b.cd:SetReverse(false) -- the usual cooldown sweep, with its numbers
        b.cd:SetCooldown(c.start, c.duration)
        b.cd:Show()
        b.warn:Hide()
        b.warnAnim:Stop()
        b.border:SetAlpha(0)
        b.icon:SetDesaturated(true)
    else
        b.cd:Hide()
        b.warn:Hide()
        b.warnAnim:Stop()
        b.border:SetAlpha(0) -- 1.8.4: no red "missing" glow on reminders any more
    end
    -- Ready (1.8.4): the pulsing gold glow of the profession cooldown button, not the red "missing" one
    if need.readyGlow and not e and not c then
        if not rawget(b, "readyGlow") then ns.AddReadyGlow(b) end
        b.readyGlow:Show()
        b.readyAnim:Play()
        b.border:SetAlpha(0)
    elseif rawget(b, "readyGlow") then
        b.readyGlow:Hide()
        b.readyAnim:Stop()
    end
    b.expiring = e
    b:Show()
end

-- Returns true when the icons were brought up to date, false when it has to try again later
local function UpdateBuffRow()
    if InCombatLockdown() or not ns.db then return false end
    if UnitIsDeadOrGhost("player") then
        shown = 0
        for _, b in ipairs(buttons) do b:Hide() end
        ns.LayoutBuffs()
        return true
    end
    -- Right after combat the game may still hide aura data for a moment: try again shortly
    if ns.AurasAreSecret() then return false end
    local ok, auraMap = pcall(ns.PlayerAuraMap)
    if not ok or not auraMap then return false end

    local needs = {}
    for _, entry in ipairs(ns.db.showBuffs and ns.BUFFS[ns.playerClass] or {}) do
        if ns.IsBuffEnabled(ns.playerClass, entry.key) then
            local ok2, need = pcall(Evaluate, entry, auraMap)
            if ok2 and need then need.key = entry.key; needs[#needs + 1] = need end
        end
    end
    -- Party members missing your buffs (Group.lua). Your own icon for the same buff takes them
    -- in: one icon, you first, the number counting everyone.
    if ns.ComputeGroupNeeds and ns.db.showBuffs then
        local okG, groupNeeds = pcall(ns.ComputeGroupNeeds)
        if okG then
            for _, g in ipairs(groupNeeds) do
                local mine
                for _, n in ipairs(needs) do
                    if n.key == g.key and n.spellID and not n.group then mine = n break end
                end
                if mine then
                    if g.expiring and (not mine.expiring or g.expiring.expires < mine.expiring.expires) then
                        mine.expiring = g.expiring
                    end
                    mine.count = 1 + (g.count or 0)
                    local others = #g.groupNames > 0 and ("Then: " .. table.concat(g.groupNames, ", ")) or nil
                    if #g.groupFar > 0 then
                        others = (others and (others .. "\n") or "") .. "|cff999999Out of range: " .. table.concat(g.groupFar, ", ") .. "|r"
                    end
                    mine.tip = (mine.tip and mine.expiring and (mine.tip .. "\n") or "") .. "Click: you first." ..
                        (others and ("\n" .. others) or "")
                else
                    needs[#needs + 1] = g
                end
            end
        end
    end
    -- Poison types already shown as "none in bags": the supply counter (Reagents.lua) skips them
    local missing = {}
    for _, need in ipairs(needs) do
        if need.missingItem and need.poisonKey then missing[need.poisonKey] = true end
    end
    ns.missingPoisons = missing
    if ns.db.showBuffs then
        local okT, tracking = pcall(TrackingNeeds, auraMap)
        if okT then
            for _, need in ipairs(tracking) do needs[#needs + 1] = need end
        end
        for _, fn in ipairs({ FoodNeed, RestedNeed }) do
            local okG, need = pcall(fn, auraMap)
            if okG and need then needs[#needs + 1] = need end
        end
        local okM, misc = pcall(MiscNeeds, auraMap)
        if okM then for _, need in ipairs(misc) do needs[#needs + 1] = need end end
        local okC, cons = pcall(ConsumableSlotNeeds, auraMap)
        if okC then for _, need in ipairs(cons) do needs[#needs + 1] = need end end
        local okS, sky = pcall(SkyborneNeeds, auraMap)
        if okS then for _, need in ipairs(sky) do table.insert(needs, 1, need) end end -- first: you may ride past
    end

    shown = math.min(#needs, MAX_BUTTONS)
    for i, b in ipairs(buttons) do
        if i <= shown then ns.ApplyReminderButton(b, needs[i]) else b:Hide() end
    end
    ns.WarnSound(needs)
    ns.LayoutBuffs()
    if ns.unlocked then ns.UpdateMovers() end
    return true
end

-- One sound when a new warning appears (not again for the same buff until it's renewed)
local warned = {}
function ns.WarnSound(needs)
    local now, fresh = {}, false
    for _, n in ipairs(needs) do
        if n.expiring then
            for _, id in ipairs(n.warnIDs or { (n.key or n.texture or "?") .. "@" .. math.floor(n.expiring.expires) }) do
                now[id] = true
                if not warned[id] then fresh = true end
            end
        end
    end
    warned = now
    if fresh and ns.db.warn.sound and ns.db.warn.percent > 0 then
        ns.PlayWarnSound()
    end
end

-- Buff row plus the trinket row (which doesn't need aura data, so it never waits)
function ns.UpdateBuffs()
    if ns.db and ns.UpdateTrinkets and not InCombatLockdown() then
        pcall(ns.UpdateTrinkets) -- its own pcall: a trinket problem can't stop the buff row
    end
    local done = UpdateBuffRow()
    if ns.db and ns.UpdateReagents then pcall(ns.UpdateReagents) end -- counters update in combat too
    return done
end

local scheduled = false
local retries = 0
local function RunScheduled()
    scheduled = false
    if ns.UpdateBuffs() or InCombatLockdown() then
        retries = 0 -- done, or combat: PLAYER_REGEN_ENABLED will ask again
        return
    end
    if retries < 20 then -- aura data not readable yet: keep trying for up to ~5 seconds
        retries = retries + 1
        scheduled = true
        C_Timer.After(0.25, RunScheduled)
    else
        retries = 0
    end
end

function ns.RequestBuffUpdate(delay)
    if scheduled or not ns.db then return end
    scheduled = true
    C_Timer.After(delay or 0.1, RunScheduled)
end
