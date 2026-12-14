local ADDON, ns = ...

local PREFIX = "|cff4fc3f7ForeverBuffsAndProcs|r: "
function ns.Print(...) print(PREFIX .. string.join(" ", tostringall(...))) end

ns.playerClass = select(2, UnitClass("player"))

---------------------------------------------------------------------------
-- Saved settings
---------------------------------------------------------------------------
-- The first setup every new install gets (the author's own Default profile, 0.9.30).
-- New characters get a copy of the Default profile, which starts as this.
local DEFAULTS = {
    buffSize = 49,
    procSize = 59,
    -- trinketSize / reagentSize: unset = same as buffSize (set from the Movers window)
    spacing = 4,
    -- Which way each group of icons grows from its position (Movers window):
    -- "center" (both ways, the old behavior), "right", "left", "down" or "up"
    grow = { buffs = "center", procs = "center", trinkets = "left", reagents = "right", cooldowns = "center", counters = "center" },
    flightWidth = 220,
    flightHeight = 18,  -- flight timer bar height (Movers > Bar height); the text grows with it
    buffPos = { x = 0, y = -189 },
    procPos = { x = 0, y = 117 },
    tooltips = true,
    hideMounted = true,
    procGlow = true,
    procArcs = true,      -- Blizzard-style spell arcs around the screen center with each proc
    procArcScale = 1,     -- arc size (1 = Blizzard's size)
    procArcAlpha = 0.8,   -- arc opacity
    procHideIcons = true, -- show only the arcs, no round proc icons (on by default; replaces procArcsOnly, which was off)
    style = "auto", -- "auto" (minimal when ElvUI is loaded), "blizzard" or "minimal"
    ammoEnabled = true,
    ammoThreshold = 50,
    utilities = {
        flight = true,         -- flight timer
        flightMasterList = true, -- at a flight master, list which routes from there are timed
        minimap = true,        -- minimap button
        versionCheck = true,   -- tell me when a newer version is out (heard from guild and group)
        minimapRing = true,    -- ...classic gold ring in every style (off: Minimal gets a thin dark edge)
        minimapAngle = 225,
        cds = {},              -- [cooldownKey] = tracked or not
        cdButton = true,       -- an icon of its own (tradePos) while a tracked cooldown is ready
        cdButtonGlow = true,   -- ...with a big pulsing gold glow
        sparkles = { quest = true, herbs = true, ore = true, objects = false, -- loot sparkles (Sparkles.lua)
            outline = true }, -- 1.8.4: the game's outline on the herb/ore/quest object instead of our star
    },
    flightPos = { x = 0, y = 260 },
    tradePos = { x = 0, y = -250 }, -- profession cooldown button (size: tradeSize, unset = buffSize)
    trinketPos = { x = -150, y = 0 },
    reagentPos = { x = 146, y = 0 },
    cooldowns = {              -- Cooldowns tab (Cooldowns.lua)
        enabled = true,
        mode = "soon",         -- "soon" (ready + 10 s before, with a timer), "ready" (only when ready), "always" (greyed with a timer)
        soon = 10,             -- seconds before ready, in "soon" mode
        sound = true,          -- a sound when one is ready
        soundKey = "buff_expire", -- Unsheath (ns.SOUNDS)
        track = {},            -- [class or "RACIALS"][key] = on/off; missing = Data.lua's `on`
        custom = {},           -- typed-in IDs: { kind = "spell"/"item", id }
        tooltipIDs = false,    -- spell and item IDs in tooltips
        trinkets = false,      -- also track the on-use trinkets you're wearing (slots 13 and 14)
        click = true,          -- clicking an icon casts the spell / uses the item
    },
    cooldownPos = { x = 0, y = 160 }, -- the cooldown tracker cluster (size cooldownSize, unset = buffSize)
    runCounters = {},          -- Utilities > Dungeon item counters: [key] = on/off; missing = Data.lua's `on`
    counterPos = { x = -150, y = -250 }, -- the dungeon item counters' row of icons (size counterSize, unset = buffSize)
    misc = {},                 -- Buffs > General > Miscellaneous: [key] = on/off; missing = Data.lua's `on`
    barsPos = { x = 0, y = 150 }, -- XP/rep bars once moved away from the minimap (kept on the bars while attached)
    bars = {                   -- XP and reputation bars (Reputation tab, Bars.lua; tracked reps are per character)
        enabled = true,
        attach = true,         -- under the minimap, as wide as it; off = at barsPos, bars.width wide
        width = 200,           -- width when not attached (Movers > Bar width)
        height = 14,           -- each bar's height (Movers > Bar height)
        hideCombat = false,    -- hide them in combat
        xp = true,             -- XP bar
        rested = true,         -- ...with rested XP
        xpHideMax = true,      -- ...not at max level
        auto = true,           -- a reputation you gain fills a free slot
    },
    skyborne = {
        enabled = true,        -- Read Leyline / Skysight reminders at ley lines and convergences
        sound = true,          -- sound once when Attuned / Charged runs out (Skyborne characters only; 1.8.4)
        soundKey = "buff_expire", -- which one, from ns.SOUNDS (1.8.3; Unsheath, like the buff warnings)
    },
    durability = {
        enabled = true,        -- repair reminder in the Supplies cluster
        threshold = 50,        -- show when an equipped item is below this % (1.8.4: 50, was 30; yellow at 50, red at 25)
        instanceWarn = true,   -- warn on screen when entering a dungeon or raid below it
        partyWarn = true,      -- ...and when your party fills up to 5
        autoRepair = false,    -- repair everything at vendors who can (off by default)
    },
    showBuffs = true,          -- whole buff reminder row (Buffs tab)
    consumables = {
        enabled = true,        -- flask / elixir / potion reminders (Consumables tab)
        openWorld = false,     -- also outside dungeons and raids
        slots = {},            -- [slotKey] = true when ticked (all off by default)
        custom = {},           -- added by item ID (1.8.4): { { id, weapon }, ... }; weapon = goes on the weapon
    },
    menuSkin = "auto",         -- look of the options and Positions windows (MenuSkins.lua)
    showProcs = true,          -- all proc alerts (Procs tab)
    reagents = {
        enabled = true,        -- supply counters (Supplies tab; settings keep the old "reagents" name)
        alwaysShow = false,    -- show counts even when there's plenty
        inCombat = false,      -- keep the counters visible in combat
        show = {},             -- [reagentKey] = on or off (on by default)
        warn = {},             -- [reagentKey] = warn below (missing = Data.lua default)
        keep = {},             -- [reagentKey] = restock target (missing = Data.lua default)
        custom = {},           -- items tracked by ID (Supplies > Items, 1.8.2): { { id, warn, keep }, ... }
        restock = false,       -- buy reagents from vendors (off by default)
        maxSpend = 10,         -- ...but never more than this many gold per visit
    },
    warn = {
        enabled = true,        -- warn before buffs run out
        percent = 10,          -- warn when this share of a buff's time is left (0 = off)
        sound = true,          -- play a sound when a warning first appears
        soundKey = "buff_expire", -- which one: a key from ns.WARN_SOUNDS (Data.lua)
        instancesOnly = false, -- only warn in dungeons, raids and battlegrounds
    },
    group = {
        enabled = true,        -- remind me to buff my party (Group buffs tab)
        pets = false,          -- include pets
        useGroupSpells = true, -- party-wide spells and Greater Blessings when it makes sense
        show = {},             -- [key] = on or off; missing means the Data.lua default
        tankNames = "",        -- backup for Thorns when nobody is marked as tank
        previewFrames = true,  -- fake unit frames while previewing (1.2.0); previewPos = where it was dragged
        soulstone = {          -- Warlock: keep your Soulstone on someone in the group (1.8.2)
            enabled = true,
            instancesOnly = false, -- only in dungeons and raids
            names = "",            -- who gets it first (names, separated by commas); then a healer, then you
        },
        blessings = {          -- [blessing key][CLASS] = true: that class gets that Blessing from you
            bless_might = { WARRIOR = true, ROGUE = true, HUNTER = true },
            bless_wisdom = { PALADIN = true, PRIEST = true, SHAMAN = true, MAGE = true, WARLOCK = true, DRUID = true },
        },
    },
    trinkets = {
        enabled = true,  -- situational trinket reminders
        slot = 13,       -- default slot: 13 (top) or 14 (bottom)
        catSlot = {},    -- [situation key] = 13 or 14; missing = the default slot
        lock = {},       -- [13] / [14] = true: never swap that slot
        swapBack = true, -- offer to put the old trinket back afterwards
        show = {},       -- [trinketKey] = on or off; missing means the Data.lua default
    },
    general = {
        gatherTracking = true, -- Find Herbs / Find Minerals reminder
        food = true,           -- remind when Well Fed is missing
        foodInstancesOnly = false, -- ...only in dungeons and raids (save expensive food at max level)
        rested = true,         -- remind when Well Rested (sleeping bag) is missing
        restedHideMax = true,  -- ...but not at max level
    },
    poisons = { main = "none", off = "none" }, -- poison key or "none"
    poisonSupplyEnabled = true,
    poisonThreshold = 5,
    shardsEnabled = true,
    shardThreshold = 10,
    demonPos = { x = 252, y = -603 }, -- kept on screen on smaller screens (ns.ApplyAnchor)
    demon = {
        enabled = true,
        size = 40,
        orientation = "horizontal", -- "vertical" or "horizontal"
        direction = "right",        -- up/down (vertical) or left/right (horizontal)
        show = { felguard = false }, -- [demonKey] = true/false
        last = nil,               -- key of the last demon summoned
    },
    procSounds = { nightfall = "mktoastie" }, -- [procKey] = sound key from ns.AllProcSounds() ("blizzard" = leave the game's sound alone)
    mutedSounds = {}, -- [soundFileID] = true, silenced while a custom proc sound is in use
    buffs = { WARLOCK = { firestone = false, spellstone = true }, DRUID = { thorns = true } }, -- [class][key] = true/false
    procs = { WARLOCK = { nightfall = true } }, -- [class][key] = true/false
}

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

---------------------------------------------------------------------------
-- Profiles
-- ForeverBuffsAndProcsDB = { profiles = { [name] = settings }, profileKeys = { ["Name - Realm"] = name } }
-- A character with no profile yet gets its own on login, named "Name - Realm", a copy of Default
-- (so nothing changes for it). Choosing a profile, Default included, is remembered by name.
---------------------------------------------------------------------------
local DEFAULT_PROFILE = "Default"
local root, charKey

local function DeepCopy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = DeepCopy(v) end
    return c
end

local function LoadRoot()
    ForeverBuffsAndProcsDB = ForeverBuffsAndProcsDB or {}
    root = ForeverBuffsAndProcsDB
    if type(root.profiles) ~= "table" then
        -- Older versions kept one set of settings at the top: it becomes the Default profile
        local old = {}
        for k, v in pairs(root) do old[k] = v end
        for k in pairs(old) do root[k] = nil end
        root.profiles = { [DEFAULT_PROFILE] = old }
    end
    root.profileKeys = root.profileKeys or {}
    root.flights = root.flights or {} -- learned flight times, shared by all characters
    root.chars = root.chars or {}     -- per-character data (profession cooldowns)
    ns.root = root
    charKey = (UnitName("player") or "?") .. " - " .. (GetRealmName() or "?")
    ns.charKey = charKey
end

-- Addon version from the .toc (shown in the options header and What's New)
function ns.Version()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local v = type(get) == "function" and get(ADDON, "Version")
    return type(v) == "string" and v ~= "" and v or "?"
end

-- After an update, one chat line points to What's New (not on a first install)
function ns.CheckWhatsNew()
    if not root then return end
    local v = ns.Version()
    if v == "?" then return end
    if root.lastVersion and root.lastVersion ~= v then
        ns.Print("updated to " .. v .. ". Type /fbp and click |cffffd100What's New|r to see the changes.")
    end
    root.lastVersion = v
end

-- One-time changes to saved profiles
local function Migrate(p)
    -- 1.8.4: durability shows yellow at 50% and red at 25%, so the old default threshold (30%) would
    -- hide the yellow stage: a profile still at 30 moves to 50, once
    local d = p.durability
    if d and not d.m184 then
        if d.threshold == 30 then d.threshold = 50 end
        d.m184 = true
    end
end

local function ActivateProfile(name)
    if not root.profiles[name] then name = DEFAULT_PROFILE end
    root.profiles[name] = root.profiles[name] or {}
    Migrate(root.profiles[name])
    CopyDefaults(DEFAULTS, root.profiles[name])
    if not charKey:find("?", 1, true) then -- never save a choice under an unknown name
        root.profileKeys[charKey] = name -- kept even for Default, so a character that chose Default stays there
    end
    ns.db = root.profiles[name]
    ns.profileName = name
end

-- On login: a character that has never had a profile gets its own, copied from Default
local function EnsureCharProfile()
    -- Default always exists and holds the full shipped setup (DEFAULTS) on a fresh install
    root.profiles[DEFAULT_PROFILE] = root.profiles[DEFAULT_PROFILE] or {}
    CopyDefaults(DEFAULTS, root.profiles[DEFAULT_PROFILE])
    if root.profileKeys[charKey] ~= nil then return end
    if charKey:find("?", 1, true) then return end -- name or realm not known yet: Default for now, try next login
    local name = charKey:gsub(" %- $", "") -- WoW Forever reports no realm name: "Mr - " becomes "Mr"
    if not root.profiles[name] then
        root.profiles[name] = DeepCopy(root.profiles[DEFAULT_PROFILE])
        ns.profileCreated = name -- one chat line at login
    end
    root.profileKeys[charKey] = name
end

function ns.ProfileNames()
    local list = {}
    for name in pairs(root.profiles) do list[#list + 1] = name end
    table.sort(list, function(a, b)
        if a == DEFAULT_PROFILE then return true elseif b == DEFAULT_PROFILE then return false end
        return a:lower() < b:lower()
    end)
    return list
end

-- Re-apply everything after the active settings table changed
local function ReapplyAll()
    ns.UpdateVisibilityDriver()
    if ns.UpdateTradeCooldowns then ns.UpdateTradeCooldowns() end
    if ns.ApplyStyle then ns.ApplyStyle() end
    if ns.UpdateProcSlots then ns.UpdateProcSlots() end
    ns.ApplyLayout()
    ns.RequestBuffUpdate()
    if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Switch this character to a profile. A new name is created as a copy of the current profile.
function ns.SetProfile(name)
    name = type(name) == "string" and strtrim(name) or ""
    if name == "" then return ns.Print("Type a profile name.") end
    if InCombatLockdown() then return ns.Print("You can't change profiles during combat.") end
    if not root.profiles[name] then
        root.profiles[name] = DeepCopy(ns.db)
        ns.Print("Created profile \"" .. name .. "\" (a copy of \"" .. ns.profileName .. "\").")
    end
    ActivateProfile(name)
    ReapplyAll()
    ns.Print("This character now uses profile \"" .. name .. "\".")
end

function ns.DeleteProfile(name)
    if InCombatLockdown() then return ns.Print("You can't change profiles during combat.") end
    if name == DEFAULT_PROFILE then return ns.Print("The Default profile can't be deleted.") end
    if not root.profiles[name] then return end
    root.profiles[name] = nil
    for key, p in pairs(root.profileKeys) do
        if p == name then root.profileKeys[key] = DEFAULT_PROFILE end -- those characters go back to Default
    end
    if ns.profileName == name then ActivateProfile(DEFAULT_PROFILE) end
    ReapplyAll()
    ns.Print("Deleted profile \"" .. name .. "\".")
end

function ns.ResetProfile()
    if InCombatLockdown() then return ns.Print("You can't change profiles during combat.") end
    wipe(ns.db)
    CopyDefaults(DEFAULTS, ns.db)
    ReapplyAll()
    ns.Print("Profile \"" .. ns.profileName .. "\" reset to defaults.")
end

function ns.IsBuffEnabled(class, key)
    local v = ns.db.buffs[class] and ns.db.buffs[class][key]
    if v == nil then
        for _, e in ipairs(ns.BUFFS[class] or {}) do
            if e.key == key then return e.default and true or false end
        end
        return false
    end
    return v
end

function ns.SetBuffEnabled(class, key, enabled)
    ns.db.buffs[class] = ns.db.buffs[class] or {}
    -- Radio groups: turning one on turns the others in the same group off
    if enabled then
        local radio
        for _, e in ipairs(ns.BUFFS[class] or {}) do
            if e.key == key then radio = e.radio end
        end
        if radio then
            for _, e in ipairs(ns.BUFFS[class]) do
                if e.radio == radio and e.key ~= key then ns.db.buffs[class][e.key] = false end
            end
        end
    end
    ns.db.buffs[class][key] = enabled and true or false
    ns.RequestBuffUpdate()
end

function ns.IsProcEnabled(class, key)
    local v = ns.db.procs[class] and ns.db.procs[class][key]
    if v == nil then return true end -- procs are on by default
    return v
end

-- A proc shows only when proc alerts are on (General switch on the Procs tab) and that proc is checked
function ns.ProcActive(key)
    return ns.db.showProcs ~= false and ns.IsProcEnabled(ns.playerClass, key)
end

function ns.SetProcEnabled(class, key, enabled)
    ns.db.procs[class] = ns.db.procs[class] or {}
    ns.db.procs[class][key] = enabled and true or false
    ns.RunOutOfCombat("procs", ns.UpdateProcSlots)
end

---------------------------------------------------------------------------
-- Spell helpers
---------------------------------------------------------------------------
function ns.SpellName(id)
    if not id then return nil end
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return (GetSpellInfo(id))
end

function ns.SpellTexture(idOrName)
    if not idOrName then return nil end
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(idOrName) end
    return (select(3, GetSpellInfo(idOrName)))
end

function ns.SpellSubtext(id)
    if C_Spell and C_Spell.GetSpellSubtext then return C_Spell.GetSpellSubtext(id) end
    return GetSpellSubtext and GetSpellSubtext(id)
end

-- "Rank 4" / "Rang 4" / "Rango 4" -> 4
function ns.ParseRank(text)
    if type(text) ~= "string" then return nil end
    local n = text:match("(%d+)")
    return n and tonumber(n) or nil
end

function ns.IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end

-- A cooldown's start time, fixed for long cooldowns that began before the computer was last started
-- (1.8.3). The game keeps the start in milliseconds of the computer's uptime in 32 bits; one from before
-- the uptime began wraps round to about 49.7 days in the future, so the time left showed 1193 hours too
-- many (Mooncloth: "1249h 47m"). A start in the future can't be real: take one wrap off.
ns.COOLDOWN_WRAP = 2 ^ 32 / 1000 -- 4294967.296 s
function ns.CooldownStart(start)
    if type(start) ~= "number" or ns.IsSecret(start) then return start end
    local now = GetTime()
    while start > now + 1 do start = start - ns.COOLDOWN_WRAP end
    return start
end

function ns.AurasAreSecret()
    return C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() or false
end

-- Scan the spellbook: localized spell name -> { id = highest-rank spellID, rank = n }
function ns.ScanSpellbook()
    local known = {}
    local function consider(spellID, name, subName)
        if not spellID or not name then return end
        local rank = ns.ParseRank(subName) or ns.ParseRank(ns.SpellSubtext(spellID)) or 0
        local cur = known[name]
        if not cur or rank > cur.rank or (rank == cur.rank and spellID > cur.id) then
            known[name] = { id = spellID, rank = rank }
        end
    end

    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines then
        local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
            if info and not info.shouldHide then
                local offset, count = info.itemIndexOffset or 0, info.numSpellBookItems or 0
                for i = offset + 1, offset + count do
                    local item = C_SpellBook.GetSpellBookItemInfo(i, bank)
                    if item and item.spellID and not item.isPassive
                        and (not Enum.SpellBookItemType or item.itemType == Enum.SpellBookItemType.Spell) then
                        consider(item.spellID, item.name, item.subName)
                    end
                end
            end
        end
    elseif GetNumSpellTabs then -- older API fallback
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, count = GetSpellTabInfo(tab)
            for i = offset + 1, offset + count do
                local name, subName = GetSpellBookItemName(i, BOOKTYPE_SPELL)
                local _, spellID = GetSpellBookItemInfo(i, BOOKTYPE_SPELL)
                consider(spellID, name, subName)
            end
        end
    end
    ns.known = known
    return known
end

-- Map of the player's helpful auras: name -> highest-rank spellID. Nil when auras are secret.
function ns.PlayerAuraMap()
    if ns.AurasAreSecret() then return nil end
    local map, icons, times, iconTimes = {}, {}, {}, {}
    ns.auraIcons = icons
    ns.auraTimes = times         -- [name] = { expires, duration } of the aura kept in map
    ns.auraIconTimes = iconTimes -- [icon] = { expires, duration }
    for i = 1, 255 do
        local aura = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
        if not aura then break end
        if ns.IsSecret(aura.name) or ns.IsSecret(aura.spellId) then return nil end
        local t = { aura.expirationTime, aura.duration }
        if aura.icon then icons[aura.icon] = true; iconTimes[aura.icon] = t end
        local prev = map[aura.name]
        if not prev then
            map[aura.name] = aura.spellId
            times[aura.name] = t
        else
            local a = ns.ParseRank(ns.SpellSubtext(aura.spellId)) or 0
            local b = ns.ParseRank(ns.SpellSubtext(prev)) or 0
            if a > b then map[aura.name] = aura.spellId; times[aura.name] = t end
        end
    end
    return map
end

---------------------------------------------------------------------------
-- Out-of-combat queue (secure frames can't be changed during combat)
---------------------------------------------------------------------------
local pending = {}
function ns.RunOutOfCombat(key, fn)
    if InCombatLockdown() then
        pending[key] = fn
    else
        fn()
    end
end

---------------------------------------------------------------------------
-- Positioning, sizing and drag-to-move
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Icon groups ("clusters"): size and which way they grow.
-- With "center" the saved position is the middle of the row (as before).
-- With a direction it is the middle of the FIRST icon, which stays put while the
-- row grows away from it, so the frame is pinned by that edge.
---------------------------------------------------------------------------
ns.GROW_CHOICES = { { "center", "Center" }, { "right", "Right" }, { "left", "Left" }, { "down", "Down" }, { "up", "Up" } }
local PIN = { center = "CENTER", right = "LEFT", left = "RIGHT", down = "TOP", up = "BOTTOM" }

-- kind: "buffs", "procs", "trinkets" or "reagents"
function ns.IconSize(kind)
    local db = ns.db
    if kind == "procs" then return db.procSize end
    if kind == "trinkets" then return db.trinketSize or db.buffSize end
    if kind == "reagents" then return db.reagentSize or db.buffSize end
    if kind == "trade" then return db.tradeSize or db.buffSize end
    if kind == "cooldowns" then return db.cooldownSize or db.buffSize end
    if kind == "counters" then return db.counterSize or db.buffSize end
    return db.buffSize
end

function ns.Grow(kind)
    local g = ns.db.grow and ns.db.grow[kind]
    return PIN[g] and g or "center"
end

local function Vertical(grow) return grow == "down" or grow == "up" end

-- Width and height of a group of count icons
function ns.ClusterDims(count, size, gap, grow)
    local length = count * size + (count - 1) * gap
    if Vertical(grow) then return size, length end
    return length, size
end

-- Where icon i sits, from the center of its anchor
function ns.ClusterOffset(i, count, size, gap, grow)
    local length = count * size + (count - 1) * gap
    local along = -length / 2 + size / 2 + (i - 1) * (size + gap)
    if grow == "left" then return -along, 0 end
    if grow == "down" then return 0, -along end
    if grow == "up" then return 0, along end
    return along, 0 -- center and right
end

-- Place an anchor: pinned by the edge it grows away from
function ns.ApplyAnchor(frame, pos, grow, size)
    frame:ClearAllPoints()
    local g = PIN[grow] and grow or "center"
    local half, dx, dy = (size or 0) / 2, 0, 0
    if g == "right" then dx = -half elseif g == "left" then dx = half
    elseif g == "down" then dy = half elseif g == "up" then dy = -half end
    local x, y = pos.x + dx, pos.y + dy
    -- Keep it on screen: positions are offsets from the middle, and smaller screens (or a larger
    -- UI scale) have less room. The saved position is left alone.
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    if type(W) == "number" and type(H) == "number" and W > 0 and H > 0 then
        local mx, my = math.max(W / 2 - 24, 0), math.max(H / 2 - 24, 0)
        x = math.max(-mx, math.min(mx, x)); y = math.max(-my, math.min(my, y))
    end
    frame:SetPoint(PIN[g], UIParent, "CENTER", x, y)
end

-- Saved position of each icon group, for its mover
local CLUSTER_OF = { buffPos = "buffs", procPos = "procs", trinketPos = "trinkets", reagentPos = "reagents", cooldownPos = "cooldowns", counterPos = "counters" }
ns.CLUSTER_OF = CLUSTER_OF

-- While dragging, a mover only knows the middle of the whole group: turn that into the saved position
function ns.PosFromCenter(posKey, anchor, x, y)
    local kind = CLUSTER_OF[posKey]
    if not kind then return x, y end
    local g, size = ns.Grow(kind), ns.IconSize(kind)
    local w, h = anchor:GetWidth() or 0, anchor:GetHeight() or 0
    if g == "right" then return x - w / 2 + size / 2, y end
    if g == "left" then return x + w / 2 - size / 2, y end
    if g == "down" then return x, y + h / 2 - size / 2 end
    if g == "up" then return x, y - h / 2 + size / 2 end
    return x, y
end

local function PlaceCluster(anchor, posKey)
    local kind = CLUSTER_OF[posKey]
    ns.ApplyAnchor(anchor, ns.db[posKey], ns.Grow(kind), ns.IconSize(kind))
end

function ns.ApplyLayout()
    ns.RunOutOfCombat("layout", function()
        PlaceCluster(ns.buffAnchor, "buffPos")
        PlaceCluster(ns.procAnchor, "procPos")
        ns.ApplyAnchor(ns.demonAnchor, ns.db.demonPos)
        ns.flightAnchor:SetSize(ns.db.flightWidth or 220, ns.db.flightHeight or 18)
        if ns.SkinFlightBar then ns.SkinFlightBar(_G.ForeverBuffsAndProcsFlightBar) end
        ns.ApplyAnchor(ns.flightAnchor, ns.db.flightPos)
        PlaceCluster(ns.trinketAnchor, "trinketPos")
        PlaceCluster(ns.reagentAnchor, "reagentPos")
        PlaceCluster(ns.cooldownAnchor, "cooldownPos")
        PlaceCluster(ns.counterAnchor, "counterPos")
        ns.ApplyAnchor(ns.tradeAnchor, ns.db.tradePos)
        if ns.UpdateTradeButton then ns.UpdateTradeButton() end
        ns.LayoutReagents()
        ns.LayoutBuffs()
        ns.LayoutTrinkets()
        ns.LayoutProcs()
        if ns.LayoutArcs then ns.LayoutArcs() end
        if ns.LayoutBars then ns.LayoutBars() end
        if ns.LayoutRunCounter then ns.LayoutRunCounter() end
        if ns.UpdateCooldowns then ns.UpdateCooldowns() end
        ns.LayoutDemons()
        ns.UpdateMovers()
    end)
end

-- Drag handle: a thin outline around the icons with its label above, so the icons
-- stay visible. While dragging, the icons themselves follow the mouse.
local function CreateMover(anchor, label, posKey)
    local m = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    m:SetFrameStrata("DIALOG")
    m:SetClampedToScreen(true)
    m:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    m:SetBackdropColor(0.3, 0.7, 1, 0.06)
    m:SetBackdropBorderColor(0.3, 0.7, 1, 0.9)
    m.text = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    m.text:SetPoint("BOTTOM", m, "TOP", 0, 3)
    m.text:SetText(label)
    m:EnableMouse(true)
    m:SetMovable(true)
    m:RegisterForDrag("LeftButton")
    m.posKey = posKey
    m.label = label
    m:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(1, 0.82, 0, 1) end)
    m:SetScript("OnLeave", function(self) ns.ColorMover(self) end)
    -- Clicking a box selects it in the Positions window (/fbp move)
    m:SetScript("OnMouseDown", function(self) ns.SelectMover(self) end)
    -- Offset of a frame's center from the screen center, or nil if it isn't placed yet
    local function CenterOffset(frame)
        local cx, cy = frame:GetCenter()
        local ux, uy = UIParent:GetCenter()
        if not (cx and ux) then return nil end
        local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
        return cx * scale - ux, cy * scale - uy
    end

    -- While dragging, the icons follow the handle's position on screen. They are never
    -- attached to the handle, so nothing can loop if something else moves them meanwhile.
    local function Follow(self)
        if InCombatLockdown() then return end
        local x, y = CenterOffset(self)
        if x then
            self.anchor:ClearAllPoints()
            self.anchor:SetPoint("CENTER", UIParent, "CENTER", x, y)
            if ns.ShowLivePosition then ns.ShowLivePosition(self, ns.PosFromCenter(posKey, self.anchor, x, y)) end
        end
    end

    m:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then return end
        local x, y = CenterOffset(self)
        if not x then return end
        -- Detach the handle from the icons before moving it
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "CENTER", x, y)
        self.dragging = true
        if self.onMove then self.onMove() end
        self:StartMoving()
        self:SetScript("OnUpdate", Follow)
    end)
    m:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self:SetScript("OnUpdate", nil)
        self.dragging = false
        local x, y = CenterOffset(self)
        if x then
            x, y = ns.PosFromCenter(posKey, self.anchor, x, y)
            ns.db[posKey].x = math.floor(x + 0.5)
            ns.db[posKey].y = math.floor(y + 0.5)
        end
        ns.ApplyLayout()
        if ns.RefreshOptions then ns.RefreshOptions() end
        if ns.RefreshPositionWindow then ns.RefreshPositionWindow() end
    end)
    m:Hide()
    m.anchor = anchor
    m.dragging = false
    return m
end

function ns.UpdateMovers()
    if ns.UpdateProcPreview then ns.UpdateProcPreview() end
    if ns.UpdateBuffPreview then ns.UpdateBuffPreview() end
    if ns.UpdateFlightPreview then ns.UpdateFlightPreview() end
    if ns.LayoutTrinkets then ns.LayoutTrinkets() end
    if ns.LayoutReagents then ns.LayoutReagents() end
    if ns.UpdateTradeButton then ns.UpdateTradeButton() end
    if ns.UpdateBars then ns.UpdateBars() end
    if ns.UpdateRunCounter then ns.UpdateRunCounter() end
    if ns.UpdateCooldowns then ns.UpdateCooldowns() end
    for _, m in ipairs({ ns.buffMover, ns.trinketMover, ns.reagentMover, ns.procMover, ns.demonMover, ns.flightMover, ns.tradeMover, ns.barsMover, ns.counterMover, ns.cooldownMover }) do
        local wanted = ns.unlocked and (m ~= ns.demonMover or ns.DemonButtonActive())
            and (m ~= ns.buffMover or ns.db.showBuffs)
            and (m ~= ns.procMover or ns.db.showProcs)
            and (m ~= ns.reagentMover or ns.db.reagents.enabled)
            and (m ~= ns.flightMover or ns.db.utilities.flight)
            and (m ~= ns.trinketMover or ns.db.trinkets.enabled)
            and (m ~= ns.tradeMover or ns.db.utilities.cdButton)
            and (m ~= ns.barsMover or ns.db.bars.enabled)
            and (m ~= ns.counterMover or ns.AnyRunCounterOn())
            and (m ~= ns.cooldownMover or ns.db.cooldowns.enabled)
        m:SetShown(wanted and true or false)
        if wanted and not m.dragging then -- never reposition a handle while it's being dragged
            -- Exactly the icons' area, plus a 2-pixel margin for the outline
            m:SetSize(math.max(m.anchor:GetWidth(), 20) + 4, math.max(m.anchor:GetHeight(), 20) + 4)
            m:ClearAllPoints()
            m:SetPoint("CENTER", m.anchor, "CENTER")
        end
    end
end

function ns.ResetPositions()
    ns.db.buffPos = { x = DEFAULTS.buffPos.x, y = DEFAULTS.buffPos.y }
    ns.db.procPos = { x = DEFAULTS.procPos.x, y = DEFAULTS.procPos.y }
    ns.db.demonPos = { x = DEFAULTS.demonPos.x, y = DEFAULTS.demonPos.y }
    ns.db.flightPos = { x = DEFAULTS.flightPos.x, y = DEFAULTS.flightPos.y }
    ns.db.trinketPos = { x = DEFAULTS.trinketPos.x, y = DEFAULTS.trinketPos.y }
    ns.db.reagentPos = { x = DEFAULTS.reagentPos.x, y = DEFAULTS.reagentPos.y }
    ns.db.tradePos = { x = DEFAULTS.tradePos.x, y = DEFAULTS.tradePos.y }
    ns.db.barsPos = { x = DEFAULTS.barsPos.x, y = DEFAULTS.barsPos.y }
    ns.db.counterPos = { x = DEFAULTS.counterPos.x, y = DEFAULTS.counterPos.y }
    ns.db.cooldownPos = { x = DEFAULTS.cooldownPos.x, y = DEFAULTS.cooldownPos.y }
    ns.db.bars.attach = true
    ns.ApplyLayout()
    if ns.RefreshOptions then ns.RefreshOptions() end
    ns.Print("Positions reset.")
end

---------------------------------------------------------------------------
-- Positions window (/fbp move): pick a box, then type X/Y, nudge with arrows,
-- center it, or drag it. "Lock Frames" finishes.
---------------------------------------------------------------------------
local posWin

local function AllMovers()
    return { ns.buffMover, ns.trinketMover, ns.reagentMover, ns.procMover, ns.demonMover, ns.flightMover, ns.tradeMover, ns.barsMover, ns.counterMover, ns.cooldownMover }
end

local function ShownMovers()
    local list = {}
    for _, m in ipairs(AllMovers()) do
        if m:IsShown() then list[#list + 1] = m end
    end
    return list
end

function ns.ColorMover(m)
    if m == ns.selectedMover and posWin and posWin:IsShown() then
        m:SetBackdropBorderColor(1, 0.82, 0, 1)
        m:SetBackdropColor(1, 0.82, 0, 0.12)
    else
        m:SetBackdropBorderColor(0.3, 0.7, 1, 0.9)
        m:SetBackdropColor(0.3, 0.7, 1, 0.06)
    end
end

function ns.SelectMover(m)
    ns.selectedMover = m
    for _, other in ipairs(AllMovers()) do ns.ColorMover(other) end
    if ns.RefreshPositionWindow then ns.RefreshPositionWindow() end
end

-- Move the selected element to an exact position
local function SetSelectedPosition(x, y)
    local m = ns.selectedMover
    if not m or InCombatLockdown() then return end
    local pos = ns.db[m.posKey]
    if m.onMove then m.onMove() end
    pos.x = math.floor((x or pos.x) + 0.5)
    pos.y = math.floor((y or pos.y) + 0.5)
    ns.ApplyLayout()
    if ns.RefreshOptions then ns.RefreshOptions() end
    ns.RefreshPositionWindow()
end

local function Nudge(dx, dy)
    local m = ns.selectedMover
    if not m then return end
    local step = IsShiftKeyDown() and 10 or 1
    local pos = ns.db[m.posKey]
    SetSelectedPosition(pos.x + dx * step, pos.y + dy * step)
end

local function ArrowButton(parent, texture, rotation, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(26, 26)
    local t = b:CreateTexture(nil, "ARTWORK")
    t:SetAllPoints()
    t:SetTexture(texture)
    if rotation then t:SetRotation(rotation) end
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnClick", onClick)
    return b
end

local function NumberBox(parent, onEnter)
    local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    eb:SetSize(60, 22)
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(6)
    eb:SetJustifyH("CENTER")
    eb:SetScript("OnEnterPressed", function(self)
        local v = tonumber(self:GetText())
        if v then onEnter(v) end
        self:ClearFocus()
    end)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); ns.RefreshPositionWindow() end)
    return eb
end

-- What the Size slider and Grow buttons change for the selected box
local function SizeSpec(m)
    local db = ns.db
    if m == ns.buffMover then return "Icon size", 20, 80, 1, function() return db.buffSize end, function(v) db.buffSize = v end end
    if m == ns.procMover then return "Icon size", 20, 120, 1, function() return db.procSize end, function(v) db.procSize = v end end
    if m == ns.trinketMover then return "Icon size", 20, 80, 1, function() return ns.IconSize("trinkets") end, function(v) db.trinketSize = v end end
    if m == ns.reagentMover then return "Icon size", 20, 80, 1, function() return ns.IconSize("reagents") end, function(v) db.reagentSize = v end end
    if m == ns.demonMover then return "Button size", 20, 80, 1, function() return db.demon.size end, function(v) db.demon.size = v end end
    if m == ns.tradeMover then return "Icon size", 20, 80, 1, function() return ns.IconSize("trade") end, function(v) db.tradeSize = v end end
    if m == ns.cooldownMover then return "Icon size", 20, 80, 1, function() return ns.IconSize("cooldowns") end, function(v) db.cooldownSize = v end end
    if m == ns.counterMover then return "Icon size", 20, 80, 1, function() return ns.IconSize("counters") end, function(v) db.counterSize = v end end
    if m == ns.flightMover then return "Bar width", 120, 400, 10, function() return db.flightWidth or 220 end, function(v) db.flightWidth = v end end
    if m == ns.barsMover then -- while attached the width follows the minimap; changing it moves them off
        return "Bar width", 80, 400, 5, function() return ns.BarsAttached() and math.floor((ns.barsAnchor:GetWidth() or 0) + 0.5) or db.bars.width end,
            function(v) if ns.BarsAttached() then db.bars.attach = false end db.bars.width = v end
    end
end

-- Bar height slider (in the Grow row's place): the flight timer and the XP/rep bars
local function HeightSpec(m)
    if m == ns.flightMover then return 10, 60, function() return ns.db.flightHeight or 18 end, function(v) ns.db.flightHeight = v end end
    if m == ns.barsMover then return 8, 30, function() return ns.db.bars.height or 14 end, function(v) ns.db.bars.height = v end end
end

-- "center"/"right"/... for icon groups; the demon button opens its list up, down, left or right
local function GetGrow(m)
    local kind = ns.CLUSTER_OF[m.posKey]
    if kind then return ns.Grow(kind) end
    if m == ns.demonMover then return ns.db.demon.direction end
end
local function SetGrow(m, g)
    if InCombatLockdown() then return end
    local kind = ns.CLUSTER_OF[m.posKey]
    if kind then
        ns.db.grow[kind] = g
    elseif m == ns.demonMover then
        ns.db.demon.orientation = (g == "left" or g == "right") and "horizontal" or "vertical"
        ns.db.demon.direction = g
    end
    ns.ApplyLayout()
    if ns.RefreshOptions then ns.RefreshOptions() end
    ns.RefreshPositionWindow()
end

local function PositionWindow()
    if posWin then return posWin end
    local w = CreateFrame("Frame", "ForeverBuffsAndProcsPositionWindow", UIParent, "BackdropTemplate")
    posWin = w
    w:SetSize(300, 270)
    w:SetPoint("TOP", UIParent, "TOP", 0, -80)
    w:SetFrameStrata("FULLSCREEN_DIALOG")
    w:SetClampedToScreen(true)
    w:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    w:SetBackdropColor(0.05, 0.05, 0.05, 0.92)
    w:SetBackdropBorderColor(0.3, 0.7, 1, 0.9)
    w:EnableMouse(true)
    w:SetMovable(true)
    w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", w.StartMoving)
    w:SetScript("OnDragStop", w.StopMovingOrSizing)

    local title = w:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 10, -8)
    title:SetText("Positions")
    w.selected = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    w.selected:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)

    -- X / Y
    local xl = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    xl:SetPoint("TOPLEFT", w.selected, "BOTTOMLEFT", 0, -14)
    xl:SetText("X")
    w.x = NumberBox(w, function(v) SetSelectedPosition(v, nil) end)
    w.x:SetPoint("LEFT", xl, "RIGHT", 10, 0)
    local yl = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    yl:SetPoint("TOPLEFT", xl, "BOTTOMLEFT", 0, -16)
    yl:SetText("Y")
    w.y = NumberBox(w, function(v) SetSelectedPosition(nil, v) end)
    w.y:SetPoint("LEFT", yl, "RIGHT", 10, 0)
    w.x:SetScript("OnTabPressed", function() w.y:SetFocus() end)
    w.y:SetScript("OnTabPressed", function() w.x:SetFocus() end)

    -- Center buttons
    local cx = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
    cx:SetSize(76, 22)
    cx:SetPoint("LEFT", w.x, "RIGHT", 10, 0)
    cx:SetText("Center X")
    cx:SetScript("OnClick", function() SetSelectedPosition(0, nil) end)
    local cy = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
    cy:SetSize(76, 22)
    cy:SetPoint("LEFT", w.y, "RIGHT", 10, 0)
    cy:SetText("Center Y")
    cy:SetScript("OnClick", function() SetSelectedPosition(nil, 0) end)

    -- Arrow pad (Shift: 10 pixels)
    local pad = CreateFrame("Frame", nil, w)
    pad:SetSize(80, 80)
    pad:SetPoint("TOPRIGHT", -8, -8)
    local up = ArrowButton(pad, "Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Up", nil, function() Nudge(0, 1) end)
    up:SetPoint("TOP")
    local down = ArrowButton(pad, "Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up", nil, function() Nudge(0, -1) end)
    down:SetPoint("BOTTOM")
    local left = ArrowButton(pad, "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up", nil, function() Nudge(-1, 0) end)
    left:SetPoint("LEFT")
    local right = ArrowButton(pad, "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up", nil, function() Nudge(1, 0) end)
    right:SetPoint("RIGHT")

    -- Size of the selected group (icon size, or the flight bar's width)
    local sl = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    sl:SetPoint("TOPLEFT", yl, "BOTTOMLEFT", 0, -22)
    local size = CreateFrame("Slider", nil, w, "BackdropTemplate")
    size:SetOrientation("HORIZONTAL")
    size:SetSize(180, 16)
    size:SetPoint("TOPLEFT", sl, "BOTTOMLEFT", 0, -6)
    size:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true, tileSize = 8, edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    size:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    size:SetObeyStepOnDrag(true)
    size.value = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    size.value:SetPoint("LEFT", size, "RIGHT", 8, 0)
    size:EnableMouseWheel(true)
    size:SetScript("OnMouseWheel", function(self, delta) self:SetValue(self:GetValue() + delta * (self.step or 1)) end)
    size:SetScript("OnValueChanged", function(self, v)
        local step = self.step or 1
        v = math.floor(v / step + 0.5) * step
        self.value:SetText(v)
        if self.updating or not self.set or InCombatLockdown() then return end
        self.set(v)
        ns.ApplyLayout()
        if ns.RefreshOptions then ns.RefreshOptions() end
        if ns.selectedMover == ns.barsMover then ns.RefreshPositionWindow() end -- may have come off the minimap
    end)
    w.sizeLabel, w.size = sl, size

    -- Flight timer only: a second slider for its height, in the Grow row's place
    local hl = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    hl:SetPoint("TOPLEFT", size, "BOTTOMLEFT", 0, -14)
    hl:SetText("Bar height")
    local height = CreateFrame("Slider", nil, w, "BackdropTemplate")
    height:SetOrientation("HORIZONTAL")
    height:SetSize(180, 16)
    height:SetPoint("TOPLEFT", hl, "BOTTOMLEFT", 0, -6)
    height:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true, tileSize = 8, edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    height:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    height:SetObeyStepOnDrag(true)
    height:SetValueStep(1)
    height.value = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    height.value:SetPoint("LEFT", height, "RIGHT", 8, 0)
    height:EnableMouseWheel(true)
    height:SetScript("OnMouseWheel", function(self, delta) self:SetValue(self:GetValue() + delta) end)
    height:SetScript("OnValueChanged", function(self, v)
        v = math.floor(v + 0.5)
        self.value:SetText(v)
        if self.updating or InCombatLockdown() or not self.set then return end
        self.set(v)
        ns.ApplyLayout()
    end)
    w.heightLabel, w.height = hl, height

    -- Which way it grows
    local gl = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    gl:SetPoint("TOPLEFT", size, "BOTTOMLEFT", 0, -14)
    gl:SetText("Grow")
    w.growLabel, w.grow = gl, {}
    local prevG
    for _, choice in ipairs(ns.GROW_CHOICES) do
        local key = choice[1]
        local b = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
        b:SetSize(44, 20)
        b:SetText(choice[2])
        if prevG then b:SetPoint("LEFT", prevG, "RIGHT", 2, 0) else b:SetPoint("LEFT", gl, "RIGHT", 8, 0) end
        b:SetScript("OnClick", function() if ns.selectedMover then SetGrow(ns.selectedMover, key) end end)
        b.key = key
        w.grow[#w.grow + 1] = b
        prevG = b
    end

    -- XP/rep bars only: put them back under the minimap (in the hint's place)
    local attach = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
    attach:SetSize(150, 22)
    attach:SetPoint("BOTTOMLEFT", 8, 9)
    attach:SetText("Attach to minimap")
    attach:SetScript("OnClick", function()
        if InCombatLockdown() then return end
        ns.db.bars.attach = true
        ns.ApplyLayout()
        if ns.RefreshOptions then ns.RefreshOptions() end
        ns.RefreshPositionWindow()
    end)
    attach:Hide()
    w.attach = attach

    local hint = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMLEFT", 10, 12)
    hint:SetWidth(150)
    hint:SetJustifyH("LEFT")
    hint:SetText("")
    hint:Hide() -- 1.7.0: no explanatory text in the menus
    w.hint = hint

    local lock = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
    lock:SetSize(96, 24)
    lock:SetPoint("BOTTOMRIGHT", -8, 8)
    lock:SetText("Lock Frames")
    lock:SetScript("OnClick", function() ns.SetUnlocked(false) end)

    w:Hide()
    if ns.SkinMenu then ns.SkinMenu(w) end -- menu skin (MenuSkins.lua)
    return w
end

function ns.RefreshPositionWindow()
    if not posWin or not posWin:IsShown() then return end
    local shown = ShownMovers()
    local valid = false
    for _, m in ipairs(shown) do if m == ns.selectedMover then valid = true end end
    if not valid then ns.selectedMover = shown[1] end
    for _, m in ipairs(AllMovers()) do ns.ColorMover(m) end
    local m = ns.selectedMover
    if m then
        local pos = ns.db[m.posKey]
        posWin.selected:SetText("Selected: |cffffd100" .. m.label .. "|r")
        if not posWin.x:HasFocus() then posWin.x:SetText(pos.x) end
        if not posWin.y:HasFocus() then posWin.y:SetText(pos.y) end
        -- Size slider for this box
        local label, lo, hi, step, get, set = SizeSpec(m)
        local s = posWin.size
        s.updating = true
        s.set = set
        s.step = step
        posWin.sizeLabel:SetText(label or "Size")
        s:SetMinMaxValues(lo or 20, hi or 80)
        s:SetValueStep(step or 1)
        s:SetValue(get and get() or 36)
        s.value:SetText(get and get() or "")
        s.updating = false
        -- Flight timer and XP/rep bars: a height slider where the Grow row would be
        local hlo, hhi, hget, hset = HeightSpec(m)
        local hasHeight = hlo ~= nil
        posWin.heightLabel:SetShown(hasHeight)
        posWin.height:SetShown(hasHeight)
        posWin.height.value:SetShown(hasHeight)
        posWin.height.set = hset
        if hasHeight then
            posWin.height.updating = true
            posWin.height:SetMinMaxValues(hlo, hhi)
            posWin.height:SetValue(hget())
            posWin.height.value:SetText(hget())
            posWin.height.updating = false
        end
        -- XP/rep bars: Attach to minimap instead of the hint
        local isBars = m == ns.barsMover
        posWin.attach:SetShown(isBars)
        if isBars then
            local on = ns.BarsAttached()
            posWin.attach:SetText(on and "Attached to minimap" or "Attach to minimap")
            if on then posWin.attach:Disable() else posWin.attach:Enable() end
        end
        -- Grow buttons: icon groups get all five; the demon list has no Center; the flight bar none
        local grow = GetGrow(m)
        posWin.growLabel:SetShown(grow ~= nil)
        for _, b in ipairs(posWin.grow) do
            local show = grow ~= nil and not (m == ns.demonMover and b.key == "center")
            b:SetShown(show)
            if b.key == grow then b:LockHighlight() else b:UnlockHighlight() end
        end
    else
        posWin.selected:SetText("Nothing to move")
        posWin.x:SetText("")
        posWin.y:SetText("")
    end
end

-- Live numbers while dragging
function ns.ShowLivePosition(m, x, y)
    if not posWin or not posWin:IsShown() then return end
    if m ~= ns.selectedMover then ns.SelectMover(m) end
    posWin.x:SetText(math.floor(x + 0.5))
    posWin.y:SetText(math.floor(y + 0.5))
end

-- /fbp move: open the Positions window (and unlock), or close it (and lock)
function ns.ToggleMoveMode()
    local w = PositionWindow()
    if w:IsShown() then
        ns.SetUnlocked(false)
    else
        if InCombatLockdown() then return ns.Print("You can't move icons during combat.") end
        ns.SetUnlocked(true)
        w:Show()
        ns.RefreshPositionWindow()
    end
end

function ns.SetUnlocked(unlocked)
    if unlocked and InCombatLockdown() then
        ns.Print("You can't move icons during combat.")
        return
    end
    ns.unlocked = unlocked
    ns.LayoutBuffs()
    ns.UpdateMovers()
    if not unlocked and posWin then posWin:Hide() end -- locking closes the Positions window
    for _, m in ipairs(AllMovers()) do ns.ColorMover(m) end
    if posWin and posWin:IsShown() then ns.RefreshPositionWindow() end
    if ns.RefreshOptions then ns.RefreshOptions() end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
ns.eventFrame = f

f:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON then return end
        LoadRoot()
        EnsureCharProfile()
        ActivateProfile(root.profileKeys[charKey] or DEFAULT_PROFILE)

        -- Secure holder: a state driver hides it in combat without any addon code running
        ns.buffAnchor = CreateFrame("Frame", "ForeverBuffsAndProcsBuffAnchor", UIParent, "SecureHandlerStateTemplate")
        ns.buffAnchor:SetSize(1, 1)
        ns.procAnchor = CreateFrame("Frame", "ForeverBuffsAndProcsProcAnchor", UIParent)
        ns.procAnchor:SetSize(1, 1)
        ns.procAnchor:SetFrameStrata("MEDIUM")
        -- Secure header for the demon button (its scripts toggle the demon list in combat)
        ns.demonAnchor = CreateFrame("Frame", "ForeverBuffsAndProcsDemonAnchor", UIParent, "SecureHandlerStateTemplate")
        ns.demonAnchor:SetSize(1, 1)
        ns.buffMover = CreateMover(ns.buffAnchor, "Buff reminders", "buffPos")
        ns.procMover = CreateMover(ns.procAnchor, "Proc alerts", "procPos")
        ns.demonMover = CreateMover(ns.demonAnchor, "Demons", "demonPos")
        ns.flightAnchor = CreateFrame("Frame", "ForeverBuffsAndProcsFlightAnchor", UIParent)
        ns.flightAnchor:SetSize(220, 18)
        ns.flightAnchor:SetFrameStrata("MEDIUM")
        ns.flightMover = CreateMover(ns.flightAnchor, "Flight timer", "flightPos")
        -- Situational trinkets: their own secure row (hidden in combat, not while mounted)
        ns.trinketAnchor = CreateFrame("Frame", "ForeverBuffsAndProcsTrinketAnchor", UIParent, "SecureHandlerStateTemplate")
        ns.trinketAnchor:SetSize(1, 1)
        ns.trinketMover = CreateMover(ns.trinketAnchor, "Trinket reminders", "trinketPos")
        -- Reagent counters: a plain (not secure) row, so it may stay visible in combat
        ns.reagentAnchor = CreateFrame("Frame", "ForeverBuffsAndProcsReagentAnchor", UIParent)
        ns.reagentAnchor:SetSize(1, 1)
        ns.reagentMover = CreateMover(ns.reagentAnchor, "Supplies", "reagentPos")
        -- Profession cooldown button: secure (its click starts the craft), hidden in combat
        ns.tradeAnchor = CreateFrame("Frame", "ForeverBuffsAndProcsTradeAnchor", UIParent, "SecureHandlerStateTemplate")
        ns.tradeAnchor:SetSize(1, 1)
        ns.tradeMover = CreateMover(ns.tradeAnchor, "Profession cooldowns", "tradePos")
        -- XP and reputation bars: plain frames under the minimap (Bars.lua)
        ns.barsAnchor = CreateFrame("Frame", "ForeverBuffsAndProcsBarsAnchor", UIParent)
        ns.barsAnchor:SetSize(200, 14)
        ns.barsMover = CreateMover(ns.barsAnchor, "XP and reputation bars", "barsPos")
        ns.barsMover.onMove = function() ns.db.bars.attach = false end -- moving them takes them off the minimap
        -- Dungeon item counter (RunCounters.lua)
        ns.counterAnchor = CreateFrame("Frame", "ForeverBuffsAndProcsCounterAnchor", UIParent)
        ns.counterAnchor:SetSize(49, 49)
        ns.counterMover = CreateMover(ns.counterAnchor, "Dungeon item counters", "counterPos")
        -- Cooldown tracker: a plain cluster, shown in combat (Cooldowns.lua)
        ns.cooldownAnchor = CreateFrame("Frame", "ForeverBuffsAndProcsCooldownAnchor", UIParent)
        ns.cooldownAnchor:SetSize(1, 1)
        ns.cooldownMover = CreateMover(ns.cooldownAnchor, "Cooldown tracker", "cooldownPos")

        ns.InitBuffs()
        ns.InitGroup()
        ns.InitTrinkets()
        ns.InitReagents()
        ns.InitDemons()
        self:UnregisterEvent("ADDON_LOADED")

    elseif event == "PLAYER_LOGIN" then
        -- Each step on its own (1.1.4): one that fails still shows its Lua error, but the rest run
        local function Step(fn, ...)
            local ok, err = pcall(fn, ...)
            if not ok then
                local handler = geterrorhandler and geterrorhandler()
                if handler then handler(err) else ns.Print("error: " .. tostring(err)) end
            end
        end
        Step(ns.ScanSpellbook)
        Step(ns.InitUtilities)
        Step(ns.InitBars)
        Step(ns.InitRunCounters)
        Step(ns.InitCooldowns)
        Step(ns.InitVersionCheck)
        Step(ns.RunOutOfCombat, "procinit", ns.InitProcs)
        Step(ns.ApplyProcSounds)
        Step(ns.ApplyStyle)
        Step(ns.ApplyLayout)
        Step(ns.RequestBuffUpdate)
        Step(ns.InitOptions)
        Step(ns.CheckWhatsNew)
        if ns.profileCreated then
            ns.Print("Created profile \"" .. ns.profileCreated .. "\" for this character (a copy of Default). Change it in /fbp > General.")
            ns.profileCreated = nil
        end

    elseif event == "PLAYER_REGEN_DISABLED" then
        if ns.unlocked then
            ns.unlocked = false -- secure icons can't be moved in combat
            ns.UpdateMovers()
            if posWin then posWin:Hide() end
            ns.Print("Combat started: positions locked. Type /fbp move again afterwards.")
        end

    elseif event == "PLAYER_REGEN_ENABLED" then
        for key, fn in pairs(pending) do
            pending[key] = nil
            fn()
        end
        ns.RequestBuffUpdate()

    elseif event == "SPELLS_CHANGED" or event == "LEARNED_SPELL_IN_SKILL_LINE" then
        ns.ScanSpellbook()
        ns.RequestBuffUpdate()
        ns.RunOutOfCombat("demons", ns.LayoutDemons)

    else
        -- UNIT_AURA, bags, equipment, zone changes...
        ns.RequestBuffUpdate()
    end
end)

f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("PLAYER_REGEN_DISABLED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("SPELLS_CHANGED")
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
f:RegisterEvent("UNIT_INVENTORY_CHANGED")
f:RegisterUnitEvent("UNIT_AURA", "player")
pcall(f.RegisterUnitEvent, f, "UNIT_PET", "player") -- Demonic Sacrifice: a demon came out or went away
f:RegisterEvent("PLAYER_DEAD")
f:RegisterEvent("PLAYER_ALIVE")
f:RegisterEvent("PLAYER_UNGHOST")
pcall(f.RegisterEvent, f, "LEARNED_SPELL_IN_SKILL_LINE")
pcall(f.RegisterEvent, f, "MINIMAP_UPDATE_TRACKING") -- Find Herbs / Find Minerals switched
-- Situational trinkets: where you are and whether you're mounted
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:RegisterEvent("ZONE_CHANGED")
f:RegisterEvent("ZONE_CHANGED_INDOORS")
pcall(f.RegisterEvent, f, "PLAYER_MOUNT_DISPLAY_CHANGED")

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
SLASH_FOREVERBUFFSANDPROCS1 = "/foreverbuffsandprocs"
SLASH_FOREVERBUFFSANDPROCS2 = "/fbp"
SlashCmdList.FOREVERBUFFSANDPROCS = function(msg)
    local origMsg = msg or ""
    msg = strtrim((msg or ""):lower())
    local cmd, arg = strsplit(" ", msg, 2)
    if cmd == "mute" or cmd == "unmute" then
        local id = tonumber(arg)
        if not id then return ns.Print("usage: /fbp " .. cmd .. " <soundFileID>") end
        ns.db.mutedSounds[id] = (cmd == "mute") or nil
        if cmd == "unmute" then UnmuteSoundFile(id) end
        ns.ApplyProcSounds()
        ns.Print((cmd == "mute" and "Muting" or "Unmuted") .. " sound file " .. id ..
            (cmd == "mute" and " while a custom proc sound is selected." or "."))
        return
    elseif cmd == "profile" then
        if arg then
            -- keep the name's capitals: take it from the original message
            ns.SetProfile(strtrim(origMsg):match("^%S+%s+(.+)$"))
        else
            ns.Print("Current profile: \"" .. ns.profileName .. "\". Profiles: " .. table.concat(ns.ProfileNames(), ", "))
        end
        return
    elseif cmd == "mutelist" then
        local any = false
        for id in pairs(ns.db.mutedSounds) do ns.Print("muted: " .. id); any = true end
        if not any then ns.Print("No sound files muted. Use /fbp mute <id>.") end
        return
    end
    if msg == "flights" or msg == "routes" then ns.ToggleRouteWindow() return end
    if cmd == "preview" then
        local kind = arg or ""
        if kind == "off" or kind == "stop" then ns.StopPreview()
        elseif kind == "raid" then ns.StartPreview("raid")
        elseif kind == "party" or kind == "" then ns.StartPreview(ns.PreviewKind() or "party")
        else ns.Print("Use /fbp preview party, /fbp preview raid or /fbp preview off.") end
        return
    end
    if msg == "move" then
        ns.ToggleMoveMode() -- Positions window: click a box, type X/Y, use arrows, or drag
    elseif msg == "debug" then
        ns.Debug()
    elseif msg == "reset" then
        ns.ResetPositions()
    else
        ns.ToggleOptions()
    end
end

---------------------------------------------------------------------------
-- Debug output, for in-game testing
---------------------------------------------------------------------------
function ns.Debug()
    if ns.DescribeBars then for _, line in ipairs(ns.DescribeBars()) do print("  " .. line) end end
    if ns.DescribeRunCounter then print("  dungeon item counter: " .. ns.DescribeRunCounter()) end
    if ns.DescribeCooldowns then print("  cooldown tracker: " .. ns.DescribeCooldowns()) end
    if ns.DescribeSkyborne then for _, line in ipairs(ns.DescribeSkyborne()) do print("  " .. line) end end
    if ns.DescribeConsumables then for _, line in ipairs(ns.DescribeConsumables()) do print("  " .. line) end end
    ns.Print("profile:", ns.profileName, "| class:", ns.playerClass, "| combat:", tostring(InCombatLockdown()), "| auras secret:", tostring(ns.AurasAreSecret()))
    ns.ScanSpellbook()
    for _, e in ipairs(ns.BUFFS[ns.playerClass] or {}) do
        local status = ns.DescribeBuff and ns.DescribeBuff(e) or "?"
        print("  buff", e.key, ns.IsBuffEnabled(ns.playerClass, e.key) and "[on]" or "[off]", status)
    end
    print("  tracking:", ns.DescribeTracking and ns.DescribeTracking() or "?")
    print("  flight:", ns.DescribeFlight(), "| cooldowns:", ns.DescribeTradeCooldowns())
    print("  minimap button:", ns.DescribeMinimapButton())
    print("  profession cooldown button:", ns.DescribeTradeButton())
    if ns.DescribeLootSparkles then print("  loot sparkles:", ns.DescribeLootSparkles()) end
    local food, rested = ns.DescribeGeneral()
    print("  food:", food, "| sleeping bag:", rested)
    if ns.DescribeMisc then print("  miscellaneous:", ns.DescribeMisc()) end
    for _, line in ipairs(ns.DescribeGroup()) do print("  " .. line) end
    for _, line in ipairs(ns.DescribeTrinkets()) do print("  " .. line) end
    for _, line in ipairs(ns.DescribeReagents()) do print("  " .. line) end
    local ammo, shards, fishing = ns.DescribeInfo()
    print("  ammo:", ammo, "| shards:", shards, "| fishing pole:", tostring(fishing))
    if C_Item and C_Item.GetWeaponEnchantInfo then
        for slot = 0, 1 do
            local list = C_Item.GetWeaponEnchantInfo(slot) or {}
            for _, en in ipairs(list) do
                print("  weapon", slot, "hasEnchant", tostring(en.hasEnchant), "type", tostring(en.enchantType),
                    "id", tostring(en.enchantID), "icon", tostring(en.enchantIconID), "time", tostring(en.timeLeft))
            end
            if #list == 0 then print("  weapon", slot, "no enchant entries") end
        end
    else
        print("  C_Item.GetWeaponEnchantInfo not available")
    end
    print("  aura sounds:", ns.DescribeProcSounds and ns.DescribeProcSounds() or "?")
    print("  proc container:", ns.procContainer and "created" or "NOT created", "| slots:", ns.procSlotCount or 0)
    for _, p in ipairs(ns.PROCS[ns.playerClass] or {}) do
        if p.usable then
            print("  proc", p.key, ns.IsProcEnabled(ns.playerClass, p.key) and "[on]" or "[off]",
                "usable", p.usable, ns.SpellName(p.usable) or "?", "|", ns.DescribeUsableProc and ns.DescribeUsableProc(p.key) or "?")
        else
            local secrecy = C_Secrets and C_Secrets.GetSpellAuraSecrecy and C_Secrets.GetSpellAuraSecrecy(p.auras[1])
            print("  proc", p.key, ns.IsProcEnabled(ns.playerClass, p.key) and "[on]" or "[off]",
                "aura", p.auras[1], ns.SpellName(p.auras[1]) or "?", "secrecy", tostring(secrecy))
        end
    end
end
