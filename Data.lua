local ADDON, ns = ...

-- Class display order for the option sub-tabs
ns.CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

--[[
  BUFFS
  Spell IDs are rank 1. The addon looks up the localized name from the ID and
  finds your highest known rank in the spellbook, so every rank works.

  kind     = "spell"  (default) cast a buff on yourself
             "imbue"  shaman weapon imbue (main hand)
             "poison" rogue poison on a weapon (uses items from your bags)
  group    = group/raid versions that also count as "buffed" (Prayer of Fortitude...)
  alts     = lower-level versions cast instead when the main spell isn't known yet
  radio    = entries sharing a radio key are "pick one" (e.g. one Blessing)
  default  = enabled by default
  label    = English fallback name (only used if the client can't name the spell)
]]
ns.BUFFS = {
    WARRIOR = {
        { key = "battle_shout", spell = 6673, default = true, label = "Battle Shout" },
    },
    PALADIN = {
        { key = "bless_might",     spell = 19740, group = { 25782 }, radio = "blessing", default = true,  label = "Blessing of Might" },
        { key = "bless_wisdom",    spell = 19742, group = { 25894 }, radio = "blessing", default = false, label = "Blessing of Wisdom" },
        { key = "bless_kings",     spell = 20217, group = { 25898 }, radio = "blessing", default = false, label = "Blessing of Kings" },
        { key = "bless_salvation", spell = 1038,  group = { 25895 }, radio = "blessing", default = false, label = "Blessing of Salvation" },
        { key = "bless_light",     spell = 19977, group = { 25890 }, radio = "blessing", default = false, label = "Blessing of Light" },
        { key = "bless_sanctuary", spell = 20911, group = { 25899 }, radio = "blessing", default = false, label = "Blessing of Sanctuary" },
        { key = "righteous_fury",  spell = 25780, default = false, label = "Righteous Fury" },
    },
    HUNTER = {
        { key = "trueshot",      spell = 19506, default = true,  label = "Trueshot Aura" },
        { key = "aspect_hawk",   spell = 13165, radio = "aspect", default = true,  label = "Aspect of the Hawk" },
        { key = "aspect_monkey", spell = 13163, radio = "aspect", default = false, label = "Aspect of the Monkey" },
        { key = "aspect_wild",   spell = 20043, radio = "aspect", default = false, label = "Aspect of the Wild" },
    },
    ROGUE = {
        -- Which poison goes on each weapon is chosen in the Rogue section of the options
        -- (ns.db.poisons.main / ns.db.poisons.off). These rows aren't listed as checkboxes.
        { key = "poison_main", kind = "poison", hand = "main", hidden = true, default = true, label = "Main hand poison" },
        { key = "poison_off",  kind = "poison", hand = "off",  hidden = true, default = true, label = "Off hand poison" },
    },
    PRIEST = {
        { key = "fortitude",         spell = 1243,  group = { 21562 }, default = true,  label = "Power Word: Fortitude" },
        { key = "inner_fire",        spell = 588,   default = true,  label = "Inner Fire" },
        { key = "divine_spirit",     spell = 14752, group = { 27681 }, default = true,  label = "Divine Spirit" },
        { key = "shadow_protection", spell = 976,   group = { 27683 }, default = false, label = "Shadow Protection" },
    },
    SHAMAN = {
        { key = "lightning_shield", spell = 324,  default = true,  label = "Lightning Shield" },
        { key = "imbue_rockbiter",  spell = 8017, kind = "imbue", radio = "imbue", default = true,  label = "Rockbiter Weapon" },
        { key = "imbue_flametongue",spell = 8024, kind = "imbue", radio = "imbue", default = false, label = "Flametongue Weapon" },
        { key = "imbue_frostbrand", spell = 8033, kind = "imbue", radio = "imbue", default = false, label = "Frostbrand Weapon" },
        { key = "imbue_windfury",   spell = 8232, kind = "imbue", radio = "imbue", default = false, label = "Windfury Weapon" },
    },
    MAGE = {
        { key = "arcane_intellect", spell = 1459, group = { 23028 }, default = true, label = "Arcane Intellect" },
        { key = "ice_armor",        spell = 7302, alts = { 168 }, radio = "armor", default = true,  label = "Ice Armor / Frost Armor" },
        { key = "mage_armor",       spell = 6117, radio = "armor", default = false, label = "Mage Armor" },
    },
    WARLOCK = {
        { key = "demon_armor", spell = 706, alts = { 687 }, default = true, label = "Demon Armor / Demon Skin" },
        -- In Forever, Firestone and Spellstone are weapon imbues (they stack with wizard oils)
        { key = "firestone",  spell = 6366, kind = "imbue", stoneWord = "Firestone",  radio = "stone", default = true,  label = "Firestone" },
        { key = "spellstone", spell = 2362, kind = "imbue", stoneWord = "Spellstone", radio = "stone", default = false, label = "Spellstone" },
        -- Demonic Sacrifice (talent): see ns.SACRIFICE_BUFFS. Summon the demon, then sacrifice it.
        { key = "demonic_sacrifice", spell = 18788, kind = "sacrifice", default = true, label = "Demonic Sacrifice" },
    },
    DRUID = {
        { key = "mark_of_the_wild", spell = 1126, group = { 21849 }, default = true,  label = "Mark of the Wild" },
        { key = "thorns",           spell = 467,  default = false, label = "Thorns" },
    },
}

ns.POISON_ORDER = { "instant", "deadly", "crippling", "mind", "wound" }

-- Rogue poison items, lowest rank first. The highest one found in your bags is used.
-- Item names are also matched as a fallback in case Forever uses different item IDs.
ns.POISONS = {
    instant   = { items = { 6947, 6949, 6950, 8926, 8927, 8928 }, label = "Instant Poison" },
    deadly    = { items = { 2892, 2893, 8984, 8985, 20844 },      label = "Deadly Poison" },
    crippling = { items = { 3775, 3776 },                          label = "Crippling Poison" },
    mind      = { items = { 5237, 6951, 9186 },                    label = "Mind-numbing Poison" },
    wound     = { items = { 10918, 10920, 10921, 10922 },          label = "Wound Poison" },
}

ns.SOUL_SHARD_ITEM = 6265

-- Gathering tracking (Buffs tab > General): Find Herbs, Find Minerals
ns.GATHER_TRACKING = { 2383, 2580 }

-- Profession cooldowns watched by the minimap button. Only ones you've learned are shown.
-- hours = Forever's cooldown, only used as a fallback when the game doesn't report the cooldown
--   (left out: the spell's base cooldown from the game is saved instead).
-- default = false: tracked but off unless you turn it on (1-hour transmutes would glow all day).
-- profession = the profession window it's crafted in (1.8.4): the button crafts it through the game's
--   craft function, which needs that window open (crafts can't be cast by name in this client).
--   skillLine = that profession's skill line ID (Alchemy 171, Tailoring 197, Leatherworking 165): the
--   button opens the window itself when it isn't open.
-- talent = true: a talent (Legacy tree): listed only while the spell is known right now, so
--   respeccing out of it removes it (casting it before doesn't count as "learned").
ns.TRADE_CDS = {
    { key = "arcanite",  spell = 17187,   profession = "Alchemy", skillLine = 171, hours = 47, fallback = "Transmute: Arcanite" },
    { key = "legionite", spell = 1317279, profession = "Alchemy", skillLine = 171, hours = 47, fallback = "Transmute: Legionite" },
    { key = "essences",  spells = { 17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566 }, profession = "Alchemy", skillLine = 171, hours = 23,
      label = "Essence transmutes" },
    { key = "iron_gold",  spell = 11479, profession = "Alchemy", skillLine = 171, hours = 1, default = false, fallback = "Transmute: Iron to Gold" },
    { key = "mithril_ts", spell = 11480, profession = "Alchemy", skillLine = 171, hours = 1, default = false, fallback = "Transmute: Mithril to Truesilver" },
    { key = "mooncloth",  spell = 18560, profession = "Tailoring", skillLine = 197, hours = 95, fallback = "Mooncloth" },
    { key = "rugged_hide", spell = 19566, profession = "Leatherworking", skillLine = 165, hours = 71, fallback = "Cure Rugged Hide" },
    { key = "salt_shaker", item = 15846, hours = 71, fallback = "Salt Shaker" },
    -- Legacy talent (1.8.3): only while specced into it
    { key = "dedicated_study", spell = 1225469, talent = true, fallback = "Dedicated Study" },
}

ns.MINIMAP_ICON = "Interface\\Icons\\INV_Misc_PocketWatch_01"

-- Reminders for every class (Buffs tab > General)
ns.WELL_FED_SPELL = 19705                          -- "Well Fed", used for its localized name
ns.WELL_FED_ICON = 136000                          -- Spell_Misc_Food, the icon of most food buffs
ns.FOOD_REMINDER_ICON = "Interface\\Icons\\INV_Misc_Food_15"     -- Cooking skill icon (Roasted Quail)
ns.RESTED_REMINDER_ICON = "Interface\\Icons\\Spell_Nature_Sleep"
ns.SLEEPING_BAG_WORD = "Sleeping Bag"

-- Buffs > General > Miscellaneous: buffs from an item, reminded only while that item is in your bags.
--   key   = saved setting (misc[key]); on = on by default
--   items = item IDs (the first one in your bags is used; the click is /use item:<id>)
--   buffs = the buff's names (spaces, hyphens and case ignored); the item's use spell name counts too
--   duration = the buff's length in seconds, used when the game gives its end time but no length
--   label = checkbox text; note = grey text beside it
ns.MISC_ITEMS = {
    { key = "arcane_censer", items = { 275730 }, buffs = { "Magical Awareness" }, duration = 7200, on = true, -- 2 hours
      label = "Missing Magical Awareness (Arcane Censer)", note = "Only with the Arcane Censer in your bags." },
}
ns.MISC_ICON = 134400

-- Cooldown tracker (Cooldowns tab, Cooldowns.lua). Rank-1 spell IDs; the highest rank you know is used,
-- and only spells in your spellbook show. All off until ticked. IDs and cd (cooldown in seconds) come from the
-- author's ForeverDatabase.lua export (Dec 2026); cd times your own casts when combat hides cooldowns.
-- RACIALS: WoW Forever's active racials (each race has two), shown when known; passives never show.
--   key = saved setting (cooldowns.track[class][key]); spell = rank-1 spell ID; cd = seconds; on = on by default
--   name = matched by name in your spellbook instead (case, spaces and hyphens ignored), for spells
--          whose ID isn't known (Forever's new racials); race = shown beside it on the Racials sub-tab
ns.COOLDOWNS = {
    WARRIOR = { -- Forever swapped Death Wish (12328) and Sweeping Strikes (12292)
        { key = "recklessness", spell = 1719, cd = 1800 }, { key = "shield_wall", spell = 871, cd = 900 }, { key = "retaliation", spell = 20230, cd = 900 },
        { key = "death_wish", spell = 12328, cd = 180 }, { key = "sweeping_strikes", spell = 12292, cd = 30 }, { key = "last_stand", spell = 12975, cd = 180 }, { key = "bloodrage", spell = 2687, cd = 60 },
        { key = "berserker_rage", spell = 18499, cd = 30 }, { key = "intercept", spell = 20252, cd = 30 }, { key = "charge", spell = 100, cd = 15 },
        { key = "pummel", spell = 6552, cd = 10 }, { key = "shield_bash", spell = 72, cd = 12 }, { key = "intimidating_shout", spell = 5246, cd = 180 },
        { key = "challenging_shout", spell = 1161, cd = 600 }, { key = "taunt", spell = 355, cd = 8 }, { key = "mocking_blow", spell = 694, cd = 120 },
    },
    PALADIN = {
        { key = "divine_shield", spell = 642, cd = 300 }, { key = "divine_protection", spell = 498, cd = 300 }, { key = "lay_on_hands", spell = 633, cd = 1200 },
        { key = "blessing_of_protection", spell = 1022, cd = 300 }, { key = "blessing_of_freedom", spell = 1044, cd = 20 },
        { key = "hammer_of_justice", spell = 853, cd = 60 }, { key = "divine_favor", spell = 20216, cd = 120 }, { key = "holy_shock", spell = 20473, cd = 10 },
        { key = "consecration", spell = 26573, cd = 8 }, { key = "repentance", spell = 20066, cd = 60 }, { key = "turn_undead", spell = 2878, cd = 30 },
        { key = "divine_intervention", spell = 19752, cd = 3600 },
    },
    HUNTER = {
        { key = "rapid_fire", spell = 3045, cd = 300 }, { key = "bestial_wrath", spell = 19574, cd = 120 }, { key = "intimidation", spell = 19577, cd = 60 },
        { key = "deterrence", spell = 19263, cd = 300 }, { key = "feign_death", spell = 5384, cd = 30 }, { key = "freezing_trap", spell = 1499, cd = 30 },
        { key = "scatter_shot", spell = 19503, cd = 30 }, { key = "concussive_shot", spell = 5116, cd = 12 }, { key = "disengage", spell = 781, cd = 5 },
        { key = "tranquilizing_shot", spell = 19801, cd = 20 }, { key = "multi_shot", spell = 2643, cd = 6 },
    },
    ROGUE = {
        { key = "adrenaline_rush", spell = 13750, cd = 300 }, { key = "blade_flurry", spell = 13877, cd = 120 }, { key = "cold_blood", spell = 14177, cd = 180 },
        { key = "preparation", spell = 14185, cd = 600 }, { key = "evasion", spell = 5277, cd = 300 }, { key = "sprint", spell = 2983, cd = 300 },
        { key = "vanish", spell = 1856, cd = 300 }, { key = "blind", spell = 2094, cd = 300 }, { key = "kick", spell = 1766, cd = 10 },
        { key = "gouge", spell = 1776, cd = 10 }, { key = "kidney_shot", spell = 408, cd = 20 }, { key = "premeditation", spell = 14183, cd = 120 },
        { key = "distract", spell = 1725, cd = 30 },
    },
    PRIEST = {
        { key = "power_infusion", spell = 10060, cd = 180 }, { key = "inner_focus", spell = 14751, cd = 180 }, { key = "psychic_scream", spell = 8122, cd = 30 },
        { key = "fade", spell = 586, cd = 30 }, { key = "fear_ward", spell = 6346, cd = 180 }, { key = "desperate_prayer", spell = 13908, cd = 600 },
        { key = "silence", spell = 15487, cd = 45 }, { key = "elunes_grace", spell = 2651, cd = 300 }, { key = "mind_blast", spell = 8092, cd = 8 },
    },
    SHAMAN = { -- no Elemental Mastery in Forever (16166 is Lightning Mastery)
        { key = "natures_swiftness", spell = 16188, cd = 180 }, { key = "mana_tide", spell = 16190, cd = 300 },
        { key = "stormstrike", spell = 17364, cd = 8 }, { key = "grounding_totem", spell = 8177, cd = 15 }, { key = "earthbind_totem", spell = 2484, cd = 15 },
        { key = "fire_nova_totem", spell = 27623, cd = 15, name = "Fire Nova Totem" }, { key = "chain_lightning", spell = 421, cd = 6 }, { key = "earth_shock", spell = 8042, cd = 6 },
        { key = "reincarnation", spell = 20608, cd = 3600 }, { key = "astral_recall", spell = 556, cd = 900 },
    },
    MAGE = {
        { key = "arcane_power", spell = 12042, cd = 180 }, { key = "presence_of_mind", spell = 12043, cd = 180 }, { key = "combustion", spell = 11129, cd = 180 },
        { key = "evocation", spell = 12051, cd = 480 }, { key = "ice_block", spell = 11958, cd = 300 }, { key = "cold_snap", spell = 12472, cd = 600 },
        { key = "ice_barrier", spell = 11426, cd = 30 }, { key = "blink", spell = 1953, cd = 15 }, { key = "counterspell", spell = 2139, cd = 30 },
        { key = "frost_nova", spell = 122, cd = 25 }, { key = "cone_of_cold", spell = 120, cd = 10 }, { key = "fire_blast", spell = 2136, cd = 8 },
        { key = "blast_wave", spell = 11113, cd = 45 },
    },
    WARLOCK = {
        { key = "death_coil", spell = 6789, cd = 120 }, { key = "howl_of_terror", spell = 5484, cd = 40 }, { key = "shadowburn", spell = 17877, cd = 15 },
        { key = "conflagrate", spell = 17962, cd = 10 }, { key = "fel_domination", spell = 18708, cd = 300 }, { key = "amplify_curse", spell = 18288, cd = 180 },
        { key = "inferno", spell = 1122, cd = 3600 },
    },
    DRUID = {
        { key = "innervate", spell = 29166, cd = 360 }, { key = "rebirth", spell = 20484, cd = 1800 }, { key = "natures_swiftness", spell = 17116, cd = 180 },
        { key = "barkskin", spell = 22812, cd = 60 }, { key = "tranquility", spell = 740, cd = 300 }, { key = "swiftmend", spell = 18562, cd = 15 },
        { key = "bash", spell = 5211, cd = 60 }, { key = "feral_charge", spell = 16979, cd = 15 },
        { key = "dash", spell = 1850, cd = 300 }, { key = "frenzied_regeneration", spell = 22842, cd = 180 }, { key = "tigers_fury", spell = 5217, cd = 30 },
        -- Shifting Power: Forever's Feral talent (replaces Tiger's Fury), 40 Energy for mana; 16 s (8 with Improved
        -- Shifting Power). Spell 1322605 (from the author, Dec 2026); the name is the fallback
        { key = "shifting_power", spell = 1322605, cd = 16, name = "Shifting Power" },
        { key = "enrage", spell = 5229, cd = 60 }, { key = "challenging_roar", spell = 5209, cd = 600 }, { key = "growl", spell = 6795, cd = 8 },
    },
    RACIALS = { -- Forever's active racials (Find Treasure is a tracking toggle; Read Leyline and Skysight
                -- have their own reminder on Buffs > Racials)
        { key = "will_to_survive", spell = 1259718, cd = 180, name = "Will to Survive", race = "Human" },
        { key = "perception", spell = 20600, cd = 180, name = "Perception", race = "Human" },
        { key = "stoneform", spell = 20594, cd = 180, name = "Stoneform", race = "Dwarf" },
        { key = "elunes_light", spell = 1259799, cd = 180, name = "Elune's Light", race = "Night Elf" },
        { key = "shadowmeld", spell = 20580, cd = 10, name = "Shadowmeld", race = "Night Elf" },
        { key = "escape_artist", spell = 20589, cd = 120, name = "Escape Artist", race = "Gnome" },
        { key = "eureka", spell = 1259812, cd = 120, name = "Eureka!", race = "Gnome" },
        { key = "walk_on_air", spell = 1259416, cd = 90, name = "Walk on Air", race = "Skyborne" },
        { key = "blood_fury", spell = 20572, cd = 120, name = "Blood Fury", race = "Orc" },
        { key = "shatter_curse", spell = 1299026, cd = 180, name = "Shatter Curse", race = "Orc" },
        { key = "will_of_the_forsaken", spell = 7744, cd = 120, name = "Will of the Forsaken", race = "Undead" },
        { key = "cannibalize", spell = 20577, cd = 120, name = "Cannibalize", race = "Undead" },
        { key = "war_stomp", spell = 20549, cd = 90, name = "War Stomp", race = "Tauren" },
        { key = "cultivation", spell = 20552, cd = 900, name = "Cultivation", race = "Tauren" },
        { key = "berserking", spell = 20554, cd = 180, name = "Berserking", race = "Troll" },
        { key = "rapid_regeneration", spell = 1260270, cd = 180, name = "Rapid Regeneration", race = "Troll" },
    },
}

-- Dungeon item counters (Dungeons tab, RunCounters.lua): icons inside a dungeon counting items looted this
-- run by anyone in the group, against a target. A new copy of the dungeon starts again. All on by default.
-- Item IDs from the author's ForeverDatabase.lua export; list from the author's in-run items list (Dec 2026).
--   key = saved setting (runCounters[key]); on = on by default; dungeon = title on the Dungeons tab
--   instanceID = GetInstanceInfo()'s 8th value; instances = dungeon names (either one matches)
--   items = item IDs; itemNames = exact names as a fallback; nameContains = part of a name (fragments)
--   target = how many you want (nil = just count); label = name shown
ns.RUN_COUNTERS = {
    { key = "brd_keys", dungeon = "Blackrock Depths", instanceID = 230, instances = { "Blackrock Depths" },
      items = { 11078 }, itemNames = { "Relic Coffer Key" }, target = 12, on = true, label = "Relic Coffer Keys" },
    { key = "brd_prison_key", dungeon = "Blackrock Depths", instanceID = 230, instances = { "Blackrock Depths" },
      items = { 11140 }, itemNames = { "Prison Cell Key" }, on = true, label = "Prison Cell Key" },
    { key = "brd_torches", dungeon = "Blackrock Depths", instanceID = 230, instances = { "Blackrock Depths" },
      items = { 11885 }, itemNames = { "Shadowforge Torch" }, target = 2, on = true, label = "Shadowforge Torches" },
    { key = "brd_ironfel", dungeon = "Blackrock Depths", instanceID = 230, instances = { "Blackrock Depths" },
      items = { 10999 }, itemNames = { "Ironfel" }, target = 1, on = true, label = "Ironfel" },
    { key = "dm_inner_key", dungeon = "Dire Maul (North)", instanceID = 429, instances = { "Dire Maul" },
      items = { 18268, 245675 }, itemNames = { "Gordok Inner Door Key" }, target = 1, on = true, label = "Gordok Inner Door Key" },
    { key = "dm_shackle_key", dungeon = "Dire Maul (North)", instanceID = 429, instances = { "Dire Maul" },
      items = { 18250 }, itemNames = { "Gordok Shackle Key" }, target = 1, on = true, label = "Gordok Shackle Key" },
    { key = "dm_tannin", dungeon = "Dire Maul (North)", instanceID = 429, instances = { "Dire Maul" },
      items = { 18240 }, itemNames = { "Ogre Tannin", "Gordok Tannin" }, target = 1, on = true, label = "Ogre Tannin" },
    { key = "scholo_viewing_key", dungeon = "Scholomance", instanceID = 289, instances = { "Scholomance" },
      items = { 13873 }, itemNames = { "Viewing Room Key" }, target = 1, on = true, label = "Viewing Room Key" },
    { key = "strat_postbox_keys", dungeon = "Stratholme", instanceID = 329, instances = { "Stratholme" },
      items = { 13302, 13303, 13304, 13305, 13306, 13307 }, nameContains = { "Postbox Key" }, target = 6, on = true,
      label = "Postbox Keys" },
    { key = "ulda_shaft", dungeon = "Uldaman", instanceID = 70, instances = { "Uldaman" },
      items = { 7741 }, itemNames = { "The Shaft of Tsol" }, target = 1, on = true, label = "The Shaft of Tsol" },
    { key = "ulda_medallion", dungeon = "Uldaman", instanceID = 70, instances = { "Uldaman" },
      items = { 7740 }, itemNames = { "Gni'kiv Medallion" }, target = 1, on = true, label = "Gni'kiv Medallion" },
    { key = "gnomer_grime", dungeon = "Gnomeregan", instanceID = 90, instances = { "Gnomeregan" },
      items = { 9308 }, itemNames = { "Grime-Encrusted Object" }, on = true, label = "Grime-Encrusted Objects" },
    { key = "shaper_crystals", dungeon = "Shaper's Terrace", instances = { "Shaper's Terrace" },
      items = { 11184, 11185, 11186, 11188 }, nameContains = { "Power Crystal" }, on = true, label = "Power Crystals" },
    { key = "barrow_brooch", dungeon = "The Barrow Deeps", instances = { "The Barrow Deeps", "Barrow Deeps" },
      items = { 277136 }, nameContains = { "Brooch of the Wardens" }, on = true, label = "Brooch of the Wardens (fragments)" },
}
ns.WELL_RESTED_NAMES = { "Well-Rested", "Well Rested" } -- the sleeping bag buff (Forever: "Well-Rested", up to 3 stacks, 2 hours)

-- Demons for the warlock summon button. Only demons you have learned are shown.
-- Demonic Sacrifice: the buff (2 hours) depends on the demon sacrificed. Forever's names, matched
-- ignoring case, spaces and hyphens. demon = ns.DEMONS key; family = UnitCreatureFamily("pet").
ns.SACRIFICE_BUFFS = {
    { demon = "imp",        buff = "Burning Shadow", family = "Imp" },
    { demon = "voidwalker", buff = "Fel Energy",     family = "Voidwalker" },
    { demon = "succubus",   buff = "Touch of Fire",  family = "Succubus" },
    { demon = "felhunter",  buff = "Fel Stamina",    family = "Felhunter" },
}
ns.SACRIFICE_DURATION = 7200

ns.DEMONS = {
    { key = "imp",        spell = 688,   default = true,  label = "Imp" },
    { key = "voidwalker", spell = 697,   default = true,  label = "Voidwalker" },
    { key = "succubus",   spell = 712,   default = true,  label = "Succubus" },
    { key = "felhunter",  spell = 691,   default = true,  label = "Felhunter" },
    { key = "felguard",   spell = 30146, default = true,  label = "Felguard" },
    { key = "inferno",    spell = 1122,  default = false, label = "Inferno" },
}

-- A game sound can be used by its FileDataID (a number) instead of a path: no file to ship.
-- The classic murloc aggro cry, "mMurlocAggroOld" (sound kit 416 = MurlocAggro).
ns.MURLOC_SOUND = 556000

-- Every sound you can pick, in every sound dropdown: proc sounds (Procs tab) and the warning
-- before buffs run out (Buffs > General > Buff Expiration). 1.3.1: one shared list.
-- To add one: put an .ogg (or .mp3) file in the addon's Sounds folder, add a line below with a
-- unique key, the name shown in the dropdowns and the file path, then fully restart WoW.
--   file = a path in the addon, or a game file's FileDataID (a number: no file to ship)
--   kit  = a game sound by its SOUNDKIT name instead; left out if the client doesn't have it
-- Keys are saved in settings: keep them when renaming (Unsheath was "Buff expire").
local SOUNDS_DIR = "Interface\\AddOns\\ForeverBuffsAndProcs\\Sounds\\"
ns.WARN_SOUND = SOUNDS_DIR .. "Unsheath.ogg" -- the default warning; Skyborne and durability warnings always use it
ns.SOUNDS = {
    { key = "buff_expire",  label = "Unsheath", file = ns.WARN_SOUND },
    { key = "finish_him",   label = "Finish Him", file = SOUNDS_DIR .. "FinishHim.ogg" },
    { key = "wilhelm",      label = "Wilhelm Scream", file = SOUNDS_DIR .. "WilhelmScream.ogg" },
    { key = "mktoastie",    label = "MKToastie", file = SOUNDS_DIR .. "MKToastie.ogg" },
    { key = "murloc",       label = "Murloc (game)", file = ns.MURLOC_SOUND },
    { key = "raid_warning", label = "Raid Warning (game)", kit = "RAID_WARNING" },
    { key = "ready_check",  label = "Ready Check (game)", kit = "READY_CHECK" },
    { key = "alarm_clock",  label = "Alarm Clock (game)", kit = "ALARM_CLOCK_WARNING_3" },
}
-- Expiring buffs: the whole list; Unsheath (first) is the default
ns.WARN_SOUNDS = ns.SOUNDS
-- Procs: "Blizzard sound" (the default: the game's own sound, no custom one), then the whole list
ns.PROC_SOUNDS = { { key = "blizzard", label = "Blizzard sound" } }
for _, snd in ipairs(ns.SOUNDS) do ns.PROC_SOUNDS[#ns.PROC_SOUNDS + 1] = snd end

--[[
  PROCS
  auras    = aura spell IDs to watch (any rank / variant)
  cast     = spell ID whose icon is shown (the spell you should cast)
  castName = fallback: look up the icon by spell name
  stacks   = only show at exactly this many stacks (0 = any)
  If no cast spell is given or found, the proc's own icon is shown.
  usable   = (instead of auras) show while this spell is usable, e.g. Execute: the game only makes
             it usable when the target is low, so no health check is needed (health is hidden).
             Greyed when in range but short on rage/mana. auras = {} for these.
  lowHealth = with usable: a "target is low" spell (Execute, Hammer of Wrath). It shows, holds a
             moment and fades out, so it isn't in the way until the mob dies; it comes back only
             after it stopped being usable. Without it (Revenge, Riposte...), the icon stays up
             for as long as the spell is usable, like any other proc.
  arc      = Blizzard's spell-activation "arc" shown around the middle of the screen with the proc:
             tex (a name from ns.ARC_TEXTURES), pos (one or more positions joined with " + ":
             Left, Right, Top, Bottom, plus "(Flipped)", "(CW)", "(CCW)", "(180)", "(vFlipped)"),
             scale, alpha (0-1), color {r, g, b} 0-255, outer (pushes it outward, in arc widths).
  Aura IDs come from WoW Forever client data, and the arc layouts follow SpellActivationOverlay.
]]
-- Arc textures: game files (FileDataIDs) that ship with the WoW Forever client, nothing bundled.
ns.ARC_TEXTURES = {
    arcane_missiles = 449486, bandits_guile = 1030393, daybreak = 459313, denounce = 511469,
    eclipse_moon = 450914, eclipse_sun = 450915, frozen_fingers = 449489, genericarc_05 = 450921,
    grand_crusader = 450925, hand_of_light = 459314, hot_streak = 449490, impact = 457658,
    maelstrom_weapon = 450927, natures_grace = 450929, nightfall = 449492, raging_blow = 962497,
    serendipity = 469752, sudden_death = 449493, sword_and_board = 449494, white_tiger = 603339,
}

ns.PROCS = {
    WARRIOR = {
        { key = "bloodthrill", auras = { 1289681 }, cast = 7384, label = "Bloodthrill (Overpower)", arc = { tex = "bandits_guile", pos = "Top (CW)", scale = 1.2, alpha = 0.92 } },
        { key = "execute", auras = {}, usable = 5308, cast = 5308, lowHealth = true, label = "Execute (target low on health)", arc = { tex = "sudden_death", pos = "Left + Right (Flipped)" } },
        { key = "revenge", auras = {}, usable = 6572, cast = 6572, label = "Revenge (after a block, dodge or parry)", arc = { tex = "sword_and_board", pos = "Left + Right (Flipped)", scale = 1.1 } },
    },
    PALADIN = {
        { key = "infusion_of_light", auras = { 53672, 437063 }, cast = 635, label = "Infusion of Light", arc = { tex = "daybreak", pos = "Left + Right (Flipped)" } },
        { key = "unsealed_wrath", auras = { 1311703, 1311701, 1311704, 1311705, 1328198, 1328206 }, stacks = 3, label = "Unsealed Wrath (3 Echoes)", arc = { tex = "denounce", pos = "Top" } },
        { key = "hammer_of_wrath", auras = {}, usable = 24275, cast = 24275, lowHealth = true, label = "Hammer of Wrath (target low on health)", arc = { tex = "grand_crusader", pos = "Left + Right (Flipped)" } },
    },
    HUNTER = {
        { key = "counterattack", auras = {}, usable = 19306, cast = 19306, label = "Counterattack (after a parry)", arc = { tex = "bandits_guile", pos = "Top (CW)", scale = 1.1 } },
        { key = "mongoose_bite", auras = {}, usable = 1495, cast = 1495, label = "Mongoose Bite (after a dodge)", arc = { tex = "bandits_guile", pos = "Top (CW)", scale = 1.1 } },
    },
    ROGUE = {
        { key = "cutthroat",   auras = { 462707 }, cast = 8676, label = "Cutthroat (Ambush)", arc = { tex = "white_tiger", pos = "Left + Right (Flipped)" } },
        { key = "riposte",     auras = {}, usable = 14251, cast = 14251, label = "Riposte (after a parry)", arc = { tex = "bandits_guile", pos = "Top (CW)" } },
    },
    PRIEST = {
        { key = "holy_purpose",    auras = { 1284536 }, cast = 15237, label = "Searing Light (free Holy Nova)", arc = { tex = "hand_of_light", pos = "Top" } },
    },
    SHAMAN = {
        { key = "maelstrom_weapon", auras = { 408505 }, cast = 403, stacks = 5, label = "Maelstrom Weapon (5 stacks)", arc = { tex = "maelstrom_weapon", pos = "Top" } },
        { key = "elemental_focus",  auras = { 16246 }, label = "Elemental Focus (Clearcasting)", arc = { tex = "genericarc_05", pos = "Left + Right (Flipped)", scale = 1.25, outer = 0.5 } },
    },
    MAGE = {
        { key = "missile_barrage",  auras = { 400589 }, cast = 5143, label = "Missile Barrage (Arcane Missiles)", arc = { tex = "arcane_missiles", pos = "Left + Right (Flipped)", scale = 0.8, color = { 103, 184, 238 } } },
        { key = "hot_streak",       auras = { 400625 }, cast = 11366, stacks = 3, label = "Hot Streak (3x Heating Up)", arc = { tex = "hot_streak", pos = "Left + Right (Flipped)" } },
        { key = "fingers_of_frost", auras = { 400670 }, castName = "Ice Lance", label = "Fingers of Frost (Ice Lance)", arc = { tex = "frozen_fingers", pos = "Left + Right (Flipped)" } },
        { key = "clearcasting",     auras = { 12536 }, label = "Clearcasting", arc = { tex = "genericarc_05", pos = "Left + Right (Flipped)", outer = 0.5 } },
    },
    WARLOCK = {
        { key = "nightfall",  auras = { 17941 },  cast = 686, label = "Nightfall (Shadow Bolt)", arc = { tex = "nightfall", pos = "Left + Right (Flipped)" } },
    },
    DRUID = {
        { key = "eclipse",        auras = { 408255, 441260 }, cast = 2912, label = "Eclipse (Starfire)", arc = { tex = "eclipse_moon", pos = "Left + Right (Flipped)" } },
        { key = "omen",           auras = { 16870 }, label = "Omen of Clarity", arc = { tex = "natures_grace", pos = "Left + Right (Flipped)" } },
    },
}

--[[
  TRINKETS (Trinkets tab)
  A reminder pops up when an enabled trinket is in your bags (not worn) and its situation applies.
  Clicking it equips the trinket in the slot picked in the options.

  Areas: WoW Forever gives some items a bonus in certain kinds of places ("area bonuses").
  The lists below come from the game's area data (English names). A place counts when the
  zone, subzone or instance name matches. Subzones (Gadgetzan, Everlook...) work too.

  Trinket fields:
    key      unique key (saved in settings)
    cat      category key from ns.TRINKET_CATEGORIES (the sub-tab it's listed under)
    items    item IDs, best rank first. The first one found in your bags is used.
    names    optional: item names matched in your bags instead (for items with many IDs)
    areas    area keys from ns.TRINKET_AREAS; any one of them is enough
    mounted  true = only while mounted (not on a flight path)
    pvp      true = only inside a battleground
    group    trinkets in the same group replace each other; the earlier one in this list wins
    default  reminder on by default
    label    English name (used if the client hasn't loaded the item yet)
    note     short line shown in the options
]]
ns.TRINKET_AREAS = {
    desert = { "Badlands", "Blasted Lands", "Desolace", "Durotar", "Silithus", "Tanaris", "The Barrens",
        "Thousand Needles", "Ahn'Qiraj", "Gates of Ahn'Qiraj", "Orgrimmar", "Ruins of Ahn'Qiraj",
        "Temple of Ahn'Qiraj", "Uldaman", "Zul'Farrak" },
    forest = { "Arathi Highlands", "Ashenvale", "Azshara", "Darkshore", "Darkspear Islands", "Dun Morogh",
        "Duskwood", "Dustwallow Marsh", "Eastern Plaguelands", "Elwynn Forest", "Felwood", "Feralas",
        "Hillsbrad Foothills", "Loch Modan", "Moonglade", "Mount Hyjal", "Mulgore", "Redridge Mountains",
        "Riverglades", "Shen'dralas", "Silverpine Forest", "Stonetalon Mountains", "Stranglethorn Vale",
        "Swamp of Sorrows", "Teldrassil", "Thalanaar", "The Hinterlands", "Tirisfal Glades", "Un'Goro Crater",
        "Western Plaguelands", "Westfall", "Wetlands", "Winterspring", "Zephras Isle", "Alterac Valley",
        "Arathi Basin", "Blackmaw Hold", "Booty Bay", "Darnassus", "Dire Maul", "Excavation Site: Wetlands",
        "Gilneas", "Krol'dok Stronghold", "Ruins of Gilneas", "Shadowfang Keep", "Stormwind City",
        "The Shaper's Terrace", "Valanaar", "Warsong Gulch", "Zul'Gurub" },
    swamp = { "Darkshore", "Dustwallow Marsh", "Feralas", "Riverglades", "Swamp of Sorrows", "Un'Goro Crater",
        "Wetlands", "Excavation Site: Wetlands", "Maraudon", "The Drowned City", "The Shaper's Terrace",
        "The Temple of Atal'Hakkar", "Sunken Temple", "Wailing Caverns" },
    wasteland = { "Badlands", "Blasted Lands", "Burning Steppes", "Deadwind Pass", "Desolace", "Durotar",
        "Eastern Plaguelands", "Felwood", "Searing Gorge", "Shen'dralas", "Silithus", "Silverpine Forest",
        "Tanaris", "The Barrens", "Tirisfal Glades", "Western Plaguelands", "Westfall", "Orgrimmar",
        "Razorfen Downs", "Razorfen Kraul", "Ruins of Lordaeron", "Stratholme", "Undercity", "Zul'Farrak" },
    haunted = { "Deadwind Pass", "Duskwood", "Eastern Plaguelands", "Felwood", "Shen'dralas", "Silverpine Forest",
        "Swamp of Sorrows", "Tirisfal Glades", "Western Plaguelands", "Dire Maul", "Gilneas", "Maraudon",
        "Naxxramas", "Razorfen Downs", "Ruins of Gilneas", "Ruins of Lordaeron", "Scarlet Monastery",
        "Scholomance", "Shadowfang Keep", "Stratholme", "The Drowned City", "The Hall of Thanes",
        "The Temple of Atal'Hakkar", "Sunken Temple", "Undercity", "Zul'Farrak", "Zul'Gurub" },
    mountain = { "Alterac Mountains", "Arathi Highlands", "Azshara", "Badlands", "Burning Steppes", "Deadwind Pass",
        "Dun Morogh", "Hillsbrad Foothills", "Loch Modan", "Mount Hyjal", "Mulgore", "Redridge Mountains",
        "Searing Gorge", "Stonetalon Mountains", "Stranglethorn Vale", "The Barrens", "The Hinterlands",
        "Thousand Needles", "Winterspring", "Zephras Isle", "Alterac Valley", "Arathi Basin", "Blackmaw Hold",
        "Blackrock Mountain", "Krol'dok Stronghold", "Thunder Bluff" },
    snowy = { "Alterac Mountains", "Dun Morogh", "Winterspring", "Alterac Valley" },
    city = { "Ahn'Qiraj", "Alcaz Prison", "Blackfathom Deeps", "Blackmaw Hold", "Blackrock Depths",
        "Blackrock Mountain", "Blackrock Spire", "Blackwing Lair", "Booty Bay", "City of Dalaran", "Darnassus",
        "Dire Maul", "Everlook", "Gadgetzan", "Gates of Ahn'Qiraj", "Gilneas", "Gnomeregan", "Ironforge",
        "Krol'dok Stronghold", "Naxxramas", "Orgrimmar", "Razorfen Downs", "Razorfen Kraul", "Ruins of Ahn'Qiraj",
        "Ruins of Gilneas", "Ruins of Lordaeron", "Scarlet Monastery", "Scholomance", "Shadowfang Keep",
        "Stormwind City", "Stratholme", "Temple of Ahn'Qiraj", "The Deadmines", "The Drowned City",
        "The Hall of Thanes", "The Stockade", "The Temple of Atal'Hakkar", "Sunken Temple", "Thunder Bluff",
        "Uldaman", "Undercity", "Valanaar", "Warsong Gulch", "Zul'Farrak", "Zul'Gurub" },
    underground = { "Alcaz Prison", "Blackmaw Hold", "Blackrock Depths", "Blackrock Spire", "Blackwing Lair",
        "Gnomeregan", "Ironforge", "Maraudon", "Molten Core", "Onyxia's Lair", "Ragefire Chasm", "The Deadmines",
        "The Hall of Thanes", "The Stockade", "Uldaman", "Undercity", "Wailing Caverns" },
    -- Not a Forever area type: where Scourgestones drop and undead are everywhere
    scourge = { "Western Plaguelands", "Eastern Plaguelands", "Stratholme", "Scholomance", "Naxxramas" },
    undeadRaid = { "Naxxramas", "Stratholme", "Scholomance" },
}

-- Sub-tabs of the Trinkets tab, in order
ns.TRINKET_CATEGORIES = {
    { key = "mount",       label = "Mounted" },
    { key = "scourge",     label = "Undead" },
    { key = "pvp",         label = "Battlegrounds" },
    { key = "desert",      label = "Desert" },
    { key = "forest",      label = "Forest" },
    { key = "swamp",       label = "Swamp" },
    { key = "wasteland",   label = "Wasteland" },
    { key = "snowy",       label = "Snowy" },
    { key = "mountain",    label = "Mountains" },
    { key = "city",        label = "Cities" },
    { key = "underground", label = "Underground" },
}

ns.TRINKETS = {
    -- Mounted: the Desert Rose (7%) beats the Carrot (3%) in the desert
    { key = "desert_rose", cat = "mount", items = { 274648 }, mounted = true, areas = { "desert" }, group = "mount", default = true,
      label = "The Desert Rose", note = "Mounted in a desert: +7% mount speed" },
    { key = "carrot", cat = "mount", items = { 11122 }, mounted = true, group = "mount", default = true,
      label = "Carrot on a Stick", note = "Mounted anywhere: +3% mount speed" },
    -- Undead: Seal and Rune of the Dawn also count as an Argent Dawn Commission
    { key = "seal_dawn", cat = "scourge", items = { 13209 }, areas = { "scourge" }, group = "dawn", default = true,
      label = "Seal of the Dawn", note = "Plaguelands, Stratholme, Scholomance, Naxxramas" },
    { key = "rune_dawn", cat = "scourge", items = { 19812 }, areas = { "scourge" }, group = "dawn", default = true,
      label = "Rune of the Dawn", note = "Plaguelands, Stratholme, Scholomance, Naxxramas" },
    { key = "ad_commission", cat = "scourge", items = { 12846 }, areas = { "scourge" }, group = "dawn", default = true,
      label = "Argent Dawn Commission", note = "Plaguelands and undead dungeons: Scourgestones drop" },
    { key = "mark_champion", cat = "scourge", items = { 23206, 23207 }, areas = { "undeadRaid" }, default = true,
      label = "Mark of the Champion", note = "Stratholme, Scholomance, Naxxramas: bonus vs undead" },
    -- Battlegrounds
    { key = "insignia", cat = "pvp", items = {}, names = { "Insignia of the Alliance", "Insignia of the Horde" }, pvp = true, default = true,
      label = "Insignia of the Alliance / Horde", note = "Inside a battleground: breaks movement effects" },
    -- Desert
    { key = "mirage_mirror", cat = "desert", items = { 277844 }, areas = { "desert" }, default = false,
      label = "Mirage Mirror", note = "Use effect: +25% more speed and invisibility" },
    { key = "winds_tanaris", cat = "desert", items = { 286556 }, areas = { "desert" }, default = false,
      label = "Winds of Tanaris", note = "Use effect: slow goes from 50% to 80%" },
    -- Forest and grassland (battlegrounds count as forest)
    { key = "rune_guard_captain", cat = "forest", items = { 19120 }, areas = { "forest" }, default = false,
      label = "Rune of the Guard Captain", note = "Attack power tripled" },
    { key = "jewel_guard_captain", cat = "forest", items = { 270225 }, areas = { "forest" }, default = false,
      label = "Jewel of the Guard Captain", note = "Spell damage and healing tripled" },
    { key = "vilebranch_medallion", cat = "forest", items = { 270275 }, areas = { "forest" }, default = false,
      label = "Cleansed Vilebranch Medallion", note = "Attack power tripled" },
    { key = "vilebranch_icon", cat = "forest", items = { 270276 }, areas = { "forest" }, default = false,
      label = "Cleansed Vilebranch Icon", note = "Spell damage and healing tripled" },
    { key = "golden_banana", cat = "forest", items = { 270226 }, areas = { "forest" }, default = false,
      label = "Golden Banana", note = "Use effect and duration doubled" },
    { key = "mysticbloom_seed", cat = "forest", items = { 277910 }, areas = { "forest" }, default = false,
      label = "Mysticbloom Seed", note = "Use effect also gives 10 Stamina" },
    { key = "royal_seal_druid", cat = "forest", items = { 18470 }, areas = { "forest" }, default = false,
      label = "Royal Seal of Eldre'Thalas (Druid)", note = "+16 Spirit" },
    { key = "rune_duty", cat = "forest", items = { 21567, 21568 }, areas = { "forest" }, default = false,
      label = "Rune of Duty", note = "Higher resistances" },
    { key = "rune_perfection", cat = "forest", items = { 21565, 21566 }, areas = { "forest" }, default = false,
      label = "Rune of Perfection", note = "More spell penetration" },
    { key = "enriched_seal", cat = "forest", items = { 271903, 271905 }, areas = { "forest" }, default = false,
      label = "Enriched Seal", note = "Triple mana per 5 sec" },
    { key = "voodoo_seal", cat = "forest", items = { 272061, 272059 }, areas = { "forest" }, default = false,
      label = "Darkspear Voodoo Seal", note = "Triple mana per 5 sec" },
    { key = "lucky_seal", cat = "forest", items = { 271906, 271904 }, areas = { "forest" }, default = false,
      label = "Volunteer's Lucky Seal", note = "Higher resistances" },
    { key = "raider_seal", cat = "forest", items = { 272060, 272062 }, areas = { "forest" }, default = false,
      label = "Relentless Raider's Seal", note = "Higher resistances" },
    -- Swamp
    { key = "briarwood_reed", cat = "swamp", items = { 12930 }, areas = { "swamp" }, default = false,
      label = "Briarwood Reed", note = "Spell damage and healing doubled" },
    -- Wasteland and haunted
    { key = "uthers_strength", cat = "wasteland", items = { 11302 }, areas = { "wasteland", "haunted" }, default = false,
      label = "Uther's Strength", note = "Wasteland or haunted: shield chance doubled" },
    { key = "sanctified_orb", cat = "wasteland", items = { 20512 }, areas = { "wasteland", "haunted" }, default = false,
      label = "Sanctified Orb", note = "Wasteland or haunted: mana restored doubled" },
    { key = "royal_seal_paladin", cat = "wasteland", items = { 18472 }, areas = { "haunted" }, default = false,
      label = "Royal Seal of Eldre'Thalas (Paladin)", note = "Haunted: +9 mana per 5 sec" },
    { key = "wastewanderer", cat = "wasteland", items = { 277950 }, areas = { "wasteland" }, default = false,
      label = "Wastewanderer Rations", note = "Wasteland: Well Fed lasts even longer" },
    -- Snowy
    { key = "frozen_heart", cat = "snowy", items = { 249469 }, areas = { "snowy" }, default = false,
      label = "Frozen Heart of the Mountain", note = "Bonus doubled" },
    { key = "everlook_bot", cat = "snowy", items = { 274760 }, areas = { "snowy" }, default = false,
      label = "Everlook Delivery Bot", note = "Needs half as many hits" },
    -- Mountains
    { key = "second_wind", cat = "mountain", items = { 11819 }, areas = { "mountain" }, default = false,
      label = "Second Wind", note = "Mana restored doubled" },
    -- Strongholds, cities and most dungeons
    { key = "mark_tyranny", cat = "city", items = { 13966 }, areas = { "city" }, default = false,
      label = "Mark of Tyranny", note = "Use effect doubled" },
    { key = "toy_soldier", cat = "city", items = { 274386 }, areas = { "city" }, default = false,
      label = "Toy Soldier", note = "Use effect doubled" },
    { key = "grip_stabilizer", cat = "city", items = { 272440 }, areas = { "city" }, default = false,
      label = "Defender's Grip Stabilizer", note = "Use effect doubled" },
    -- Underground
    { key = "royal_seal_priest", cat = "underground", items = { 18469 }, areas = { "underground" }, default = false,
      label = "Royal Seal of Eldre'Thalas (Priest)", note = "+16 Spirit" },
}

ns.TRINKET_SLOT_ICON = "Interface\\PaperDoll\\UI-PaperDoll-Slot-Trinket"

--[[
  GROUP BUFFS (Group buffs tab): buffs you cast on party members (not yourself; that's the Buffs tab)
    key         same key as the matching ns.BUFFS row, so your own icon and the party's merge into one
    spell       rank 1 spell ID (your highest known rank is used)
    groupSpell  rank 1 of the party-wide version, used when 2+ in range need it and you have the reagent
    reagents    [rank of groupSpell] = itemID it uses (the last one is used for higher ranks)
    mana        only players who use mana (and pets with mana)
    tanks       only party members marked as tank, or named in the tank box
    default     on by default
]]
ns.GROUP_BUFFS = {
    PRIEST = {
        { key = "fortitude", spell = 1243, groupSpell = 21562, reagents = { 17028, 17029 }, default = true,
          label = "Power Word: Fortitude" },
        { key = "divine_spirit", spell = 14752, groupSpell = 27681, reagents = { 17029 }, mana = true, default = true,
          label = "Divine Spirit" },
        { key = "shadow_protection", spell = 976, groupSpell = 27683, reagents = { 17029 }, default = false,
          label = "Shadow Protection" },
    },
    MAGE = {
        { key = "arcane_intellect", spell = 1459, groupSpell = 23028, reagents = { 17020 }, mana = true, default = true,
          label = "Arcane Intellect" },
    },
    DRUID = {
        { key = "mark_of_the_wild", spell = 1126, groupSpell = 21849, reagents = { 17021, 17026 }, default = true,
          label = "Mark of the Wild" },
        { key = "thorns", spell = 467, tanks = true, default = true, label = "Thorns (tanks only)" },
    },
}
-- Classes that get a Group buffs sub-tab, in order
ns.GROUP_BUFF_CLASSES = { "PALADIN", "PRIEST", "MAGE", "DRUID", "WARLOCK" }

-- Warlock Soulstone in groups (Group buffs > Warlock, 1.8.2): keep your Soulstone on someone.
-- Your stone on anyone counts; when it's missing (or running low), one icon in the buff row puts it
-- on the first of: the names you typed, a healer (role, else a healing class), anyone who can resurrect
-- (same classes, any role; 1.8.4), yourself (only when the group has none of those).
--   buffs = the buff on the stoned player (any rank; spaces, hyphens and case ignored)
--   items = soulstones, best first; itemWord = fallback (any bag item with this in its name)
--   create = Create Soulstone ranks, best first (the best one you know makes a new stone)
ns.SOULSTONE = {
    buffs = { "Soulstone Resurrection" },
    items = { 16896, 16895, 16893, 16892, 5232 },      -- Major, Greater, Soulstone, Lesser, Minor
    itemWord = "Soulstone",
    create = { 20757, 20756, 20755, 20752, 693 },      -- Create Soulstone (Major ... Minor)
    healers = { "PRIEST", "PALADIN", "SHAMAN", "DRUID" }, -- healing classes, who can also resurrect: by class
                                                       -- when nobody has the healer role, then in any role
    icon = 136210,                                      -- Spell_Shadow_SoulGem
}

-- Paladin Blessings per class. Rows come from ns.BUFFS.PALADIN (the bless_* keys); `group` there is
-- the Greater Blessing, which needs a Symbol of Kings and reaches every party member of that class.
ns.SYMBOL_OF_KINGS = 21177
ns.BLESSING_KEYS = { "bless_might", "bless_wisdom", "bless_kings", "bless_salvation", "bless_light", "bless_sanctuary" }
ns.MANA_LESS_CLASSES = { WARRIOR = true, ROGUE = true }

ns.WARN_MIN_SECONDS = 20 -- never warn later than this, even for short buffs

--[[
  REAGENTS (Supplies tab): counters in their own cluster, shown when you're low.
  Only reagents for spells you know count. Each reagent has a list of `choices`, tried in order:
  the first whose spell you know (at least at `minRank` when given) decides which item is counted.
    key        unique key (saved in settings)
    label      name shown in the options
    choices    { { item = itemID, spell = rank-1 spellID, minRank = n }, ... }
    warn       default "warn below this many"
    keep       default restock target at a vendor (restocking is off by default)
    note       what it's for
]]
ns.REAGENTS = {
    PRIEST = {
        { key = "candles", label = "Holy / Sacred Candle", warn = 10, keep = 20, note = "Prayer of Fortitude, Spirit, Shadow Protection",
          choices = { { item = 17029, spell = 21562, minRank = 2 }, { item = 17029, spell = 27681 }, { item = 17029, spell = 27683 },
                      { item = 17028, spell = 21562 } } },
        { key = "feather_priest", label = "Light Feather", warn = 10, keep = 20, note = "Levitate",
          choices = { { item = 17056, spell = 1706 } } },
    },
    MAGE = {
        { key = "arcane_powder", label = "Arcane Powder", warn = 20, keep = 40, note = "Arcane Brilliance",
          choices = { { item = 17020, spell = 23028 } } },
        { key = "rune_teleport", label = "Rune of Teleportation", warn = 5, keep = 10, note = "Teleports",
          choices = { { item = 17031, spell = 3561 }, { item = 17031, spell = 3562 }, { item = 17031, spell = 3565 },
                      { item = 17031, spell = 3567 }, { item = 17031, spell = 3563 }, { item = 17031, spell = 3566 } } },
        { key = "rune_portal", label = "Rune of Portals", warn = 5, keep = 10, note = "Portals",
          choices = { { item = 17032, spell = 10059 }, { item = 17032, spell = 11416 }, { item = 17032, spell = 11419 },
                      { item = 17032, spell = 11417 }, { item = 17032, spell = 11418 }, { item = 17032, spell = 11420 } } },
        { key = "feather_mage", label = "Light Feather", warn = 10, keep = 20, note = "Slow Fall",
          choices = { { item = 17056, spell = 130 } } },
    },
    DRUID = {
        { key = "gotw", label = "Wild Berries / Wild Thornroot", warn = 10, keep = 20, note = "Gift of the Wild",
          choices = { { item = 17026, spell = 21849, minRank = 2 }, { item = 17021, spell = 21849 } } },
        { key = "rebirth_seed", label = "Rebirth seed", warn = 2, keep = 5, note = "Rebirth (the seed for your rank)",
          choices = { { item = 17038, spell = 20484, minRank = 5 }, { item = 17037, spell = 20484, minRank = 4 },
                      { item = 17036, spell = 20484, minRank = 3 }, { item = 17035, spell = 20484, minRank = 2 },
                      { item = 17034, spell = 20484 } } },
    },
    PALADIN = {
        { key = "symbol_kings", label = "Symbol of Kings", warn = 20, keep = 40, note = "Greater Blessings",
          choices = { { item = 21177, spell = 25782 }, { item = 21177, spell = 25894 }, { item = 21177, spell = 25898 },
                      { item = 21177, spell = 25890 }, { item = 21177, spell = 25895 }, { item = 21177, spell = 25899 } } },
        { key = "symbol_divinity", label = "Symbol of Divinity", warn = 2, keep = 5, note = "Divine Intervention",
          choices = { { item = 17033, spell = 19752 } } },
    },
    SHAMAN = {
        { key = "ankh", label = "Ankh", warn = 2, keep = 5, note = "Reincarnation",
          choices = { { item = 17030, spell = 20608 } } },
        { key = "fish_oil", label = "Fish Oil", warn = 5, keep = 10, note = "Water Walking",
          choices = { { item = 17058, spell = 546 } } },
        { key = "fish_scales", label = "Shiny Fish Scales", warn = 5, keep = 10, note = "Water Breathing",
          choices = { { item = 17057, spell = 131 } } },
    },
    WARLOCK = {
        { key = "infernal_stone", label = "Infernal Stone", warn = 1, keep = 3, note = "Inferno",
          choices = { { item = 5565, spell = 1122 } } },
        { key = "demonic_figurine", label = "Demonic Figurine", warn = 1, keep = 3, note = "Ritual of Doom",
          choices = { { item = 16583, spell = 18540 } } },
    },
    ROGUE = {
        { key = "flash_powder", label = "Flash Powder", warn = 5, keep = 10, note = "Vanish",
          choices = { { item = 5140, spell = 1856 } } },
        { key = "blinding_powder", label = "Blinding Powder", warn = 5, keep = 10, note = "Blind",
          choices = { { item = 5530, spell = 2094 } } },
    },
}

-- Buff food is found by this text in its tooltip (English client)
ns.WELL_FED_WORDS = { "well fed" }

-- Durability (Supplies cluster): equipped slots that wear out, and the reminder's icon
ns.DURABILITY_SLOTS = { 1, 3, 5, 6, 7, 8, 9, 10, 16, 17, 18 }
ns.REPAIR_ICON = 136241 -- Trade_BlackSmithing (anvil and hammer)

--[[
  SKYBORNE racials (Buffs > Racials): at a ley line (Alliance) or an elemental convergence (Horde),
  one cast gives a 1-hour buff that makes the racial stronger. The reminder (clickable, anywhere) shows
  while that buff is missing; you click it once you're on the spot (1.8.4: the addon can't tell
  where the spots are, so the at-the-spot check and the top-up time were removed).
    spells   the racial's name(s) in your spellbook; ids = its spell ID(s), when known
    buffs    the 1-hour buff the cast gives there
    where    "a leyline": the tooltip says "Click on <where> to cast <spell>"
]]
ns.SKYBORNE = {
    -- Read Leyline: spell 1259705, Attuned for 1 hour when a leyline is nearby (confirmed in game, Dec 2026)
    { key = "leyline", label = "Read Leyline (Alliance)", spells = { "Read Leyline", "Read Ley Line" }, ids = { 1259705 },
      buffs = { "Attuned" }, where = "a leyline",
      what = "Attuned: Read Leyline gives 100% regeneration for an hour" },
    { key = "skysight", label = "Skysight (Horde)", spells = { "Skysight" },
      buffs = { "Charged" }, where = "an elemental convergence",
      what = "Charged: Skysight gives 30% speed for an hour", dismounts = true },
}

--[[
  CONSUMABLE SLOTS (Consumables tab): flasks, elixirs and buff potions.
  One reminder per ticked slot, in dungeons and raids (or everywhere with "Also in the open world").
  Items in one slot overwrite each other in Classic, so a buff from any of them covers the slot.
  The buff an item gives is read from the item itself (C_Item.GetItemSpell), so no buff IDs here.
  Left-click uses your choice; right-click picks another from your bags (Consumables.lua picker).
    key      saved in settings
    label    shown in the options and the picker title
    noun     "Choose your <noun>" in the picker
    items    item IDs in this slot (any order; the picker sorts by name)
    note     a few examples for the options
]]
-- Consumables tab (1.8.3): a title per type, its items under it, in two columns (col 1 = left).
-- Each slot below has a type; Food is the buff food reminder (moved from Buffs > General).
ns.CONSUMABLE_TYPES = {
    { key = "food", label = "Food", col = 1 },
    { key = "flasks", label = "Flasks", col = 1 },
    { key = "potions", label = "Potions", col = 1 },
    { key = "other", label = "Other", col = 1 },
    { key = "elixirs", label = "Elixirs", col = 2 },
    { key = "weapon", label = "Weapon", col = 2 }, -- oils and stones (1.8.4)
}
ns.CONSUMABLE_SLOTS = {
    { key = "flask", type = "flasks", label = "Flask", noun = "flask", note = "Titans, Distilled Wisdom, Supreme Power, Chromatic Resistance",
      items = { 13510, 13511, 13512, 13513 } },
    { key = "agility", type = "elixirs", label = "Agility elixir", noun = "agility elixir", note = "Mongoose, Greater Agility",
      items = { 13452, 9187, 8949, 3390, 2457 } },
    { key = "strength", type = "elixirs", label = "Strength", noun = "strength elixir", note = "Giants, Juju Power",
      items = { 9206, 12451, 3391, 2454 } },
    { key = "attack_power", type = "elixirs", label = "Attack power", noun = "attack power item", note = "Juju Might, Winterfall Firewater",
      items = { 12460, 12820 } },
    { key = "spell_power", type = "elixirs", label = "Spell power", noun = "spell power elixir", note = "Greater Arcane, Shadow Power, Greater Firepower, Frost Power",
      items = { 13454, 9155, 9264, 21546, 6373, 17708 } },
    { key = "armor", type = "elixirs", label = "Armor", noun = "defense elixir", note = "Superior Defense, Greater Defense",
      items = { 13445, 8951, 3389, 5997 } },
    { key = "health", type = "elixirs", label = "Health", noun = "health elixir", note = "Fortitude, Major Troll's Blood, Gift of Arthas",
      items = { 3825, 20004, 3826, 9088 } },
    { key = "mana", type = "elixirs", label = "Mana", noun = "mana elixir", note = "Mageblood Potion, Elixir of Sages",
      items = { 20007, 13447 } },
    { key = "zanza", type = "potions", label = "Zanza", noun = "Zanza potion", note = "Spirit, Swiftness, Sheen of Zanza",
      items = { 20079, 20081, 20080 } },
    { key = "blasted_lands", type = "other", label = "Blasted Lands", noun = "Blasted Lands buff", note = "R.O.I.D.S., Lung Juice, Cerebral Cortex, Scorpok, Gizzard Gum",
      items = { 8410, 8411, 8412, 8423, 8424 } },
    { key = "protection", type = "potions", label = "Protection potion", noun = "protection potion", note = "Greater Fire/Shadow/Nature/Frost/Arcane Protection, Free Action",
      items = { 13457, 13459, 13458, 13456, 13461, 6049, 5634 } },
    -- Weapon oils and stones (1.8.4): temporary enchants on the main hand, not buffs on you. weapon = true:
    -- covered while the main hand has any temporary enchant (one at a time per weapon); the click uses
    -- the item, then applies it to the main hand (/use 16), like poisons. Best first.
    { key = "wizard_oil", type = "weapon", weapon = true, label = "Wizard Oil", noun = "wizard oil",
      note = "Brilliant, Wizard, Lesser and Minor Wizard Oil (spell power, on your main hand)",
      items = { 20749, 20750, 20746, 20744 } },
    { key = "mana_oil", type = "weapon", weapon = true, label = "Mana Oil", noun = "mana oil",
      note = "Brilliant, Lesser and Minor Mana Oil (mana regeneration, on your main hand)",
      items = { 20748, 20747, 20745 } },
    { key = "sharpening", type = "weapon", weapon = true, label = "Sharpening Stone", noun = "sharpening stone",
      note = "Elemental, Dense, Solid, Heavy, Coarse and Rough Sharpening Stone (bladed weapons, main hand)",
      items = { 18262, 12404, 7964, 2871, 2863, 2862 } },
    { key = "weightstone", type = "weapon", weapon = true, label = "Weightstone", noun = "weightstone",
      note = "Dense, Solid, Heavy, Coarse and Rough Weightstone (blunt weapons, main hand)",
      items = { 12643, 7965, 3241, 3240, 3239 } },
}

---------------------------------------------------------------------------
-- Header buttons (options window)
---------------------------------------------------------------------------
-- Donation page shown (copyable) by the Donate button. Empty = "coming soon".
ns.DONATE_URL = "https://ko-fi.com/wickedjay"
-- Discord server shown (copyable) by the Support button (1.8.2). Empty = "coming soon".
ns.DISCORD_URL = "https://discord.gg/spQzeSDYmq"

-- Credits (options header > Credits). One line each: what, by whom, and where it's from.
ns.CREDITS = {
    { what = "\"Finish Him\" sound effect", who = "QuickSounds", url = "https://quicksounds.com" },
    { what = "Proc aura IDs and spell arc layouts for WoW Forever", who = "SpellActivationOverlay (addon)" },
}

-- What's New: newest first. Each version keeps a short list of plain-language notes.
ns.CHANGELOG = {
    { version = "1.8.5", notes = {
        "Cooldowns > Druid: Shifting Power (Feral talent), shown only when you have the talent.",
        "Fix: weapon oils and stones were never reminded while a Firestone or Spellstone was on the weapon. In Forever they go on together, so the stone no longer counts as the oil.",
        "Fix: an oil's running-out warning used the stone's time when both were on the weapon.",
    } },
    { version = "1.8.4", notes = {
        "Fix: the profession cooldown button now really crafts (Mooncloth, transmutes). It opens the profession window itself when needed.",
        "Soulstone: goes on your healer, or anyone who can resurrect, never on you while one of them is in the group (it always went on you). Hidden while on cooldown, with a gold glow when it's ready.",
        "Consumables: weapon oils and stones (Wizard Oil, Mana Oil, Sharpening Stone, Weightstone), for the main hand and an off-hand weapon.",
        "Consumables: add any item by its ID (up to 4), a buff item or an oil.",
        "Herbs and ore: the game outlines the node you're at (Utilities > Loot sparkles), and quest items keep their sparkles. Fix: no sparkle on herbs and ore.",
        "Skyborne: a clickable Read Leyline / Skysight icon while Attuned / Charged is missing, and a sound when it runs out.",
        "Durability glows yellow at 50% and red at 25% (warnings now from 50%). No more red glow on other icons.",
        "Minimap button: slides along the sides of a square minimap (ElvUI).",
        "Fix: mounted trinkets (Desert Rose, Carrot on a Stick) no longer flash when combat ends; they only show while you're mounted.",
        "Fix: rested XP on the XP bar was too faint to see with the Blizzard look; it's now a stronger pink.",
    } },
    { version = "1.8.3", notes = {
        "Dedicated Study (Legacy talent) is now a tracked profession cooldown, shown only while you're specced into it.",
        "Profession cooldowns moved to Cooldowns > Professions (from Utilities).",
        "Buffs, Cooldowns and Supplies: sub-tabs in two rows, with General, Racials and Professions (or Items) on top and the classes below.",
        "Consumables tab grouped by type in two columns (Food, Flasks, Potions, Other, Elixirs). The food reminder moved here from Buffs > General.",
        "Skyborne racials: the reminder and its sound are for Skyborne characters only, and the sound is picked from a dropdown.",
        "Supplies: no more empty Warrior and Hunter sub-tabs.",
        "Fix: long cooldowns started before your computer was last restarted showed about 1,193 hours too many (e.g. Mooncloth at 1249h).",
    } },
    { version = "1.8.2", notes = {
        "Track any item by its ID (Supplies > Items), for any class: Packets of Tharlendris Seeds, Un'Goro Soil and so on. Each one shows with your supplies when you're low, with its own Warn below and Keep amounts (restocking buys it only when Keep is above 0).",
        "Soulstone reminder for Warlocks in a group (Group buffs > Warlock): an icon when your Soulstone isn't on anyone or is running out. The click puts it on the names you typed, else a healer, else you, and creates a soulstone first if you have none. Option: only in dungeons and raids.",
        "New Support button at the top of the options window, with the Discord link ready to copy.",
        "Tells you when a newer version is out: copies of the addon in your guild and group share their version (General > Updates).",
        "Fix: the profession cooldown button didn't craft Mooncloth. It now casts the craft directly (the old /cast tried to use the Mooncloth item of the same name).",
    } },
    { version = "1.8.1", notes = {
        "Dungeon item counters for more dungeons (Dungeons tab, all on): Blackrock Depths (Relic Coffer Keys, Prison Cell Key, Shadowforge Torches, Ironfel), Dire Maul North (Gordok keys, Ogre Tannin), Scholomance (Viewing Room Key), Stratholme (Postbox Keys), Uldaman (Shaft of Tsol, Gni'kiv Medallion), Gnomeregan (Grime-Encrusted Objects), Shaper's Terrace (Power Crystals) and The Barrow Deeps (Brooch of the Wardens fragments).",
        "One icon per item in a row; hover one to see who looted how many this run. Items without a set amount just count up.",
        "The Dungeons tab lists each dungeon as a title with its items underneath, in two columns.",
        "Cooldowns tab: each class's cooldowns in two columns.",
    } },
    { version = "1.8.0", notes = {
        "Cooldown tracker: a new Cooldowns tab and its own group of icons. Tick the cooldowns you want on each class tab, plus Forever's racials (grouped by race), your equipped on-use trinkets, or any spell or item by its ID.",
        "Three ways to show them: when ready and 10 seconds before (with a timer), only when ready, or always (greyed out with a timer while on cooldown). A sound when one is ready (Unsheath by default).",
        "Click a cooldown icon to cast the spell or use the item. In combat the icons keep their places and waiting ones fade out.",
        "Optional spell and item IDs in tooltips (Cooldowns > General).",
        "Demonic Sacrifice (Warlock, when specced into it): reminds you when the buff is missing or running out. The icon summons the right demon, then sacrifices it.",
        "Blackrock Depths key counter (new Dungeons tab): counts Relic Coffer Keys looted by your group this run, out of 12, and who looted them. Starts again for each new run.",
        "Options rearranged: minimap button on General, Positions and Profile always at the bottom right of General, Loot sparkles on Utilities. Tabs fit their names and wrap onto a second row.",
    } },
    { version = "1.7.0", notes = {
        "XP and reputation bars under the minimap, like ElvUI's: an XP bar with rested XP, and up to 5 reputation bars. They go below ElvUI's info panel and bars, and can be moved, sized or attached again with Movers.",
        "New Reputation tab: tick up to 5 reputations, reorder or remove them (saved per character). Reputations you gain fill free slots by themselves, except ones you untick.",
        "Arcane Censer: a reminder for Magical Awareness when the Censer is in your bags (Buffs > General > Miscellaneous), with a warning before its 2 hours run out.",
        "Food reminder: new \"Only in dungeons and raids\" option, to save expensive food at max level. The running-out warning follows it.",
        "Removed proc alerts that aren't real procs: Rapid Killing, Remorseless Attacks, Martyrdom, Nature's Grace and Decimation.",
        "Quest givers no longer get a sparkle or the game's interact icon (they already have their quest markers).",
        "Cleaner menus: the grey explanation lines are gone; a row's description now shows when you hover its checkbox.",
    } },
    { version = "1.6.0", notes = {
        "Loot sparkles (General tab): lootable quest items sparkle again, even after a graphics preset turns the outline back on.",
        "Herbs and ore veins: the nearest one you can gather gets a gold sparkle and the game's gathering icon (grey sparkle if your skill is too low). Quest objects can sparkle too (off by default, since Questie marks them).",
        "Proc alerts now show only the spell arcs by default; tick off Arcs only (no icons) on the Procs tab to get the round icons back.",
        "Your own game settings are saved and come back when you switch the sparkles off.",
        "Fixed overlapping text on the General tab.",
    } },
    { version = "1.5.0", notes = {
        "Spell arcs: Blizzard's glowing proc shapes around the middle of the screen, for every proc alert. They work in combat and come and go with the proc.",
        "Arc size and opacity sliders (General tab); Spell arcs and Arcs only (no icons) switches on the Procs tab. Arcs pulse with Pulsing glow, preview while frames are unlocked, and Execute's fade and grey out with its icon.",
    } },
    { version = "1.4.0", notes = {
        "New proc alerts: Execute and Hammer of Wrath when your target is low (they show, then fade so they're not in the way), and Revenge, Riposte, Counterattack and Mongoose Bite after a block, dodge or parry.",
        "New sounds: Finish Him and Wilhelm Scream. Every sound is now in every sound dropdown (procs and expiring buffs), game sounds included. Buff expire is now called Unsheath.",
        "Credits button in the options header.",
        "What's New, Donate, Credits and Learned routes windows are solid, so the text is easy to read.",
        "Proc icons are always round (the option is gone).",
    } },
    { version = "1.3.0", notes = {
        "Learned flight routes: a list of every timed route with its time (/fbp flights, or Utilities > Flight timer > Learned routes), with a filter.",
        "At a flight master, a list beside the map shows which routes from there aren't timed yet (switch under Utilities).",
        "Flight timer: set its height too (Movers > Bar height); the text grows with it.",
        "With the ElvUI dark menu skin, all text in the addon's windows uses your ElvUI font.",
    } },
    { version = "1.2.0", notes = {
        "Group buffs preview: fake unit frames, like a raid-frame addon's test mode. Class colours, tanks and healers, dead and out-of-range players, and which of your buffs each one has, is missing or is running out.",
        "Click a fake player to pretend to buff them. Drag the window anywhere; its close button stops the preview. Switch: Group buffs > Show fake unit frames.",
    } },
    { version = "1.1.5", notes = {
        "The minimap button no longer glows: the profession cooldown button shows when a cooldown is ready. Its tooltip still lists them.",
    } },
    { version = "1.1.4", notes = {
        "Fix: Lua error at login (Skin.lua:136) from the new minimap glow; it also stopped the rest of the addon's login setup.",
        "If a login step ever fails again, the others still run.",
    } },
    { version = "1.1.3", notes = {
        "Fix: after logging in, the food reminder could say there's no buff food in your bags until a /reload.",
    } },
    { version = "1.1.2", notes = {
        "Mrrglglgl! A murloc sound for procs and expiring buffs (the game's own murloc aggro cry).",
    } },
    { version = "1.1.1", notes = {
        "Supplies: icons are no longer always red. They stay normal while low (gold number) and turn red only when critical: gear at 10% or less, or none left.",
        "Supply icons now follow your icon style (Blizzard or Minimal) like the other icons.",
    } },
    { version = "1.1.0", notes = {
        "Profession cooldowns get their own button: it appears with a big pulsing gold glow when a cooldown is ready, and clicking it makes the craft. Move and resize it with Movers.",
        "The minimap button's ready glow is bigger, brighter and faster.",
        "Trinkets: a situational trinket worn where it doesn't help (like the Argent Dawn Commission outside the Plaguelands) now always brings up the last normal trinket you wore in that slot, even after a relog.",
    } },
    { version = "1.0.1", notes = {
        "Buff Expiration: choose the warning sound (Buffs > General). Buff expire, Raid Warning, Ready Check or Alarm Clock; picking one plays it.",
    } },
    { version = "1.0.0", notes = {
        "First public release on CurseForge.",
    } },
    { version = "0.9.35", notes = {
        "The Procs tab now sits right after Buffs (General, Buffs, Procs, Group buffs, ...).",
    } },
    { version = "0.9.34", notes = {
        "The Donate button's label is green so it stands out, like ElvUI's.",
    } },
    { version = "0.9.33", notes = {
        "Fix: round proc icons showed flat grey edges (the icon's own frame). The frame is now trimmed and the circle sits just inside the icon, in the unlocked preview too.",
    } },
    { version = "0.9.32", notes = {
        "Fix: round proc icons could show square corners when a proc refreshed or stacked (the game's own icon came back behind ours).",
    } },
    { version = "0.9.31", notes = {
        "Donate now shows the author's Ko-fi page (ko-fi.com/wickedjay), ready to copy.",
    } },
    { version = "0.9.30", notes = {
        "New installs start with a ready-made setup: bigger icons, set positions and grow directions, food and Well Rested reminders, Spellstone and the MKToastie Nightfall sound for Warlocks, and more.",
        "Each new character gets its own copy of the Default profile; the profile you pick is kept until you change it.",
        "Profiles made for a character without a realm name are just called by the character's name.",
        "Icon groups always stay on screen, even when saved for a bigger screen.",
    } },
    { version = "0.9.29", notes = {
        "Checkboxes look the same everywhere: the Blizzard check mark with the Blizzard menu skin, a gold square with ElvUI dark.",
        "Fix: checkboxes on sub-tabs (class buffs and procs, trinket situations, profession cooldowns) kept the Blizzard tick under ElvUI.",
        "Each character now gets its own profile (\"Name - Realm\", a copy of Default) the first time it logs in without one.",
    } },
    { version = "0.9.28", notes = {
        "Movers window: a Size slider for the selected group (icon size, the demon button, or the flight bar's width).",
        "Movers window: Grow buttons (Center, Right, Left, Down, Up) for buff, proc, trinket and supply icons, and the demon list's direction.",
        "Trinket and Supplies icons can now have their own size (they follow the buff icon size until you change them).",
    } },
    { version = "0.9.27", notes = {
        "Fixed: item icons next to checkboxes (Supplies, Consumables, food, poisons, demons) vanished with ElvUI's skins, leaving a gap.",
        "Supplies: sliders line up under the item name; the durability warnings sit under Durability.",
        "Rogue poisons: \"None\" lines up with the poison names.",
    } },
    { version = "0.9.26", notes = {
        "Buff warnings moved to Buffs > General, under the new title \"Buff Expiration\".",
        "Same look everywhere: section titles in yellow, labels beside checkboxes and above sliders in white.",
        "Buffs and Procs tabs got titles (Buff reminders, Proc alerts) above their on/off switch.",
    } },
    { version = "0.9.25", notes = {
        "Trinkets: each situation can pick its own slot (for example Mounted in slot 1, Undead in slot 2), so both can be worn at once.",
        "Trinkets: Lock slot 1 / Lock slot 2 keep your main trinket from ever being swapped out.",
    } },
    { version = "0.9.24", notes = {
        "Fixed: the Rogue poison note and the restock chat message now point to the Supplies tab (it was renamed from Reagents).",
    } },
    { version = "0.9.23", notes = {
        "Tidier options: every tab starts with its on/off switch at the top left.",
        "New header above the tabs: Movers, What's New, Donate, and a Search box to find any option.",
        "Buff warnings and sounds moved to the General tab. Skyborne got its own Racials sub-tab.",
        "Proc glow and round proc icons moved to the Procs tab. The demon button moved to Utilities.",
        "Position sliders removed from General (use Movers). Reset positions stays.",
        "Tabs reordered: General, Buffs, Group buffs, Consumables, Trinkets, Supplies, Procs, Utilities.",
    } },
    { version = "0.9.22", notes = {
        "New Consumables tab: flasks, elixirs and buff potions. Dungeons and raids by default, open world optional.",
    } },
    { version = "0.9.21", notes = { "The sleeping bag now unrolls at your feet in one click." } },
    { version = "0.9.20", notes = { "Fixed: the Well-Rested warning now fires before it runs out." } },
    { version = "0.9.19", notes = { "Classic gold ring around the minimap button, in every style." } },
    { version = "0.9.18", notes = { "Menu skins: Blizzard or an ElvUI-style dark skin." } },
    { version = "0.9.17", notes = { "Skyborne: Read Leyline and Skysight reminders, with a 30-minute top-up." } },
    { version = "0.9.16", notes = {
        "Repair reminder, with warnings when entering a dungeon or when your party fills up.",
        "Optional auto-repair (off by default). The reagent cluster is now called Supplies.",
    } },
    { version = "0.9.15", notes = { "Food picker: right-click the food icon to choose, left-click to eat." } },
    { version = "0.9.14", notes = {
        "Reagent counters in their own group of icons, with ammo, soul shards and poisons.",
        "Optional vendor restock (off by default).",
    } },
    { version = "0.9.11", notes = { "Warnings before buffs run out, including party buffs, food and Well-Rested." } },
    { version = "0.9.9", notes = { "Group buffs tab, with a Blessing grid per class for Paladins." } },
    { version = "0.9.8", notes = { "Situational trinket reminders." } },
}
