local ADDON, ns = ...

--[[
  How procs are shown on WoW Forever:
  During combat, the game hides aura information from addons ("secret values").
  So we can't check for procs ourselves. Instead we hand Blizzard's AuraContainer
  a list of aura IDs per slot; the game shows each slot's button only while that
  aura is on you. We hide the button's own icon and draw the spell-to-cast icon
  inside it, so it appears and disappears together with the proc.
]]

local LoadAddOn = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
local slots = {}        -- key -> { proc = proc, button = auraButton }
local previews = {}     -- textures shown while unlocked

local function ProcList()
    return ns.PROCS[ns.playerClass] or {}
end

local function ProcTexture(proc)
    local tex = proc.cast and ns.SpellTexture(proc.cast)
    if not tex and proc.castName then tex = ns.SpellTexture(proc.castName) end
    if not tex then tex = ns.SpellTexture(proc.auras[1] or proc.usable) end
    return tex or 134400
end
ns.ProcTexture = ProcTexture

-- Enabled procs in display order, so icons sit side by side without gaps between enabled ones
local function EnabledProcs()
    local list = {}
    for _, proc in ipairs(ProcList()) do
        if ns.ProcActive(proc.key) then list[#list + 1] = proc end
    end
    return list
end

local function SlotOffset(index, count) -- x, y from the anchor's center
    return ns.ClusterOffset(index, count, ns.db.procSize, ns.db.spacing, ns.Grow("procs"))
end

-- Round icons: a circular mask on a texture (kept so it can be switched back to square)
local CIRCLE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local masks, masked = {}, {} -- per texture: its circle mask, and whether it's applied

-- `inset` pulls the circle that many pixels inside the texture, so it never touches the edges.
local function SetRound(owner, tex, round, inset)
    if not owner.CreateMaskTexture or not tex.AddMaskTexture then return end
    if not masks[tex] then
        local mask = owner:CreateMaskTexture()
        mask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        masks[tex] = mask
    end
    local mask, i = masks[tex], inset or 0
    mask:ClearAllPoints()
    mask:SetPoint("TOPLEFT", tex, "TOPLEFT", i, -i)
    mask:SetPoint("BOTTOMRIGHT", tex, "BOTTOMRIGHT", -i, i)
    if round and not masked[tex] then
        tex:AddMaskTexture(masks[tex])
        masked[tex] = true
    elseif not round and masked[tex] then
        tex:RemoveMaskTexture(masks[tex])
        masked[tex] = nil
    end
end
ns.SetRoundTexture = SetRound

-- Proc icon look: round or square (option), in Blizzard or minimal (ElvUI-like) style.
-- The glow is a gold ring/edge (bar.ring) or Blizzard's square action-button glow (bar.border).
local FLAT = "Interface\\Buttons\\WHITE8x8"
-- Every icon has a grey bevelled frame drawn into its artwork. It's trimmed off in both shapes:
-- in round mode the frame's straight edges otherwise showed inside the circle (0.9.33).
local ICON_CROP = { 0.08, 0.92, 0.08, 0.92 }
local ROUND_INSET = 1 -- the round icon's circle sits 1 px inside the icon

-- "Arcs only": the icon (and its ring) is invisible, the bar stays so its arcs still come and go
function ns.ArcsOnly()
    return ns.db and ns.db.procArcs and ns.db.procHideIcons and true or false
end

local function HideIconParts(bar)
    local hide = ns.ArcsOnly()
    bar.icon:SetAlpha(hide and 0 or 1)
    if bar.cooldown then bar.cooldown:SetAlpha(hide and 0 or 1) end
    if hide then
        for _, part in ipairs({ bar.ring, bar.border }) do
            if part then part:Hide(); if part.pulse then part.pulse:Stop() end end
        end
    end
end

local function ApplyShape(bar)
    local minimal = ns.IsMinimal()
    local round = true -- proc icons are always round (1.3.1: the option was removed)
    local glow = ns.db.procGlow

    SetRound(bar, bar.icon, round, ROUND_INSET)
    bar.icon:ClearAllPoints()
    if minimal then
        bar.icon:SetPoint("TOPLEFT", 1, -1)
        bar.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        bar.icon:SetTexCoord(unpack(ICON_CROP))
    else
        bar.icon:SetAllPoints()
        bar.icon:SetTexCoord(unpack(ICON_CROP))
    end
    if bar.cooldown and bar.cooldown.SetSwipeTexture then
        bar.cooldown:SetSwipeTexture(round and CIRCLE_MASK or FLAT)
        if bar.cooldown.SetUseCircularEdge then bar.cooldown:SetUseCircularEdge(round) end
    end

    local ring, square = bar.ring, bar.border
    if ring then
        SetRound(bar, ring, round)
        ring:ClearAllPoints()
        if minimal then
            -- always a thin frame (square or round): a pulsing gold edge with the glow on,
            -- a 1-pixel black edge without
            local pad = glow and 2 or 0
            ring:SetPoint("TOPLEFT", -pad, pad)
            ring:SetPoint("BOTTOMRIGHT", pad, -pad)
            if glow then ring:SetVertexColor(1, 0.82, 0.2, 1) else ring:SetVertexColor(0, 0, 0, 1) end
            ring:Show()
        else
            ring:SetPoint("TOPLEFT", -3, 3)
            ring:SetPoint("BOTTOMRIGHT", 3, -3)
            ring:SetVertexColor(1, 0.82, 0.2, 1)
            ring:SetShown(glow and round)
        end
        local pulse = glow and (minimal or round)
        if pulse then ring.pulse:Play() else ring.pulse:Stop() end
    end
    local squareGlow = glow and not round and not minimal
    square:SetShown(squareGlow)
    if squareGlow then square.pulse:Play() else square.pulse:Stop() end
    HideIconParts(bar)
end

-- Blizzard's aura button keeps its own square icon (and any border) under our round one. The game
-- shows that icon again when the aura is refreshed or gains a stack, so its corners stuck out past
-- the round icon. Every texture of the button itself is kept at alpha 0, whatever the game does
-- with it later (alpha isn't touched by Show or SetTexture; a hook undoes SetAlpha).
local function KeepInvisible(tex)
    if not tex or rawget(tex, "fbpGone") then return end
    rawset(tex, "fbpGone", true)
    tex:SetAlpha(0)
    if hooksecurefunc then
        hooksecurefunc(tex, "SetAlpha", function(t, a) if a ~= 0 then t:SetAlpha(0) end end)
    end
end
ns.KeepProcTextureInvisible = KeepInvisible

local function InitButton(button, proc)
    local bar = button.bar
    if not bar then return end -- template missing: leave Blizzard's default look
    button:EnableMouse(false)
    if button.GetIcon and button:GetIcon() then
        -- The client keeps overwriting this icon with the aura's own icon, so we hide it
        -- and draw the spell-to-cast icon ourselves (same approach as SpellActivationOverlay).
        button:GetIcon():Hide()
        KeepInvisible(button:GetIcon())
    end
    for _, r in ipairs({ button:GetRegions() }) do -- borders and anything else drawn on the button itself
        if r.GetObjectType and r:GetObjectType() == "Texture" then pcall(KeepInvisible, r) end
    end
    local fill = bar.GetStatusBarTexture and bar:GetStatusBarTexture() -- the bar's own fill (square)
    if fill then pcall(KeepInvisible, fill) end
    bar.icon:SetTexture(ProcTexture(proc))
    if ns.AttachArcs then ns.AttachArcs(bar, proc) end -- shown and hidden with the bar

    local stacks = proc.stacks or 0
    if button.SetApplicationBar then
        if stacks > 0 then
            if Enum.StatusBarFillStyle and Enum.StatusBarFillStyle.StandardNoRangeFill then
                bar:SetFillStyle(Enum.StatusBarFillStyle.StandardNoRangeFill)
            end
            button:SetApplicationBar(bar, { minApplications = stacks, maxApplications = stacks })
        else
            button:SetApplicationBar(bar, { minApplications = 0, maxApplications = 1 })
        end
    else
        bar:Show()
    end
    if button.SetDurationCooldown then button:SetDurationCooldown(bar.cooldown) end

    ApplyShape(bar)
end

function ns.InitProcs()
    if ns.procContainer or #ProcList() == 0 then return end
    if LoadAddOn then
        local loaded, reason = LoadAddOn("Blizzard_AuraContainer")
        if not loaded and reason ~= "ALREADY_LOADED" then
            ns.Print("Proc alerts unavailable: Blizzard_AuraContainer didn't load (" .. tostring(reason) .. ").")
            return
        end
    end
    local ok, container = pcall(CreateFrame, "AuraContainer", "ForeverBuffsAndProcsAuraContainer", ns.procAnchor, "CustomAuraContainerTemplate")
    if not ok or not container or not container.AddAuraSlot then
        ns.Print("Proc alerts unavailable: this client has no aura containers.")
        return
    end
    container:SetAllPoints(ns.procAnchor)
    container:SetFrameStrata("MEDIUM")
    container:SetUnit("player")
    container:SetEnabled(true)
    ns.procContainer = container

    local count = 0
    for _, proc in ipairs(ProcList()) do
        local ids = {}
        for _, id in ipairs(proc.auras) do ids[id] = true end
        local slot = { proc = proc }
        if proc.usable then -- not an aura: our own button, shown while the spell is usable
            slot.button = ns.CreateUsableProcButton(proc)
            slots[proc.key] = slot
            count = count + 1
        else
        local okSlot, button = pcall(container.AddAuraSlot, container, proc.key, "HELPFUL", {
            templateNames = { "ForeverBuffsAndProcsAuraButtonTemplate" },
            initializeFrame = function(b)
                slot.button = b
                InitButton(b, proc)
                ns.LayoutProcs()
            end,
            candidateFilters = { includeSpellIDs = ids },
        })
        if okSlot then
            slot.button = slot.button or button
            slots[proc.key] = slot
            count = count + 1
        else
            ns.Print("Couldn't create proc slot for " .. proc.key .. ": " .. tostring(button))
        end
        end
    end
    ns.procSlotCount = count
    ns.UpdateUsableProcs()
    ns.UpdateProcSlots()
    ns.ApplyProcSounds()
end

-- Enable/disable slots to match the options, then lay them out
function ns.UpdateProcSlots()
    if ns.ApplyProcSounds then ns.ApplyProcSounds() end
    if not ns.procContainer then return end
    for key, slot in pairs(slots) do
        local enabled = ns.ProcActive(key)
        if slot.proc.usable then
            -- our own button: UpdateUsableProcs shows it
        elseif ns.procContainer.SetAuraSlotEnabled then
            pcall(ns.procContainer.SetAuraSlotEnabled, ns.procContainer, key, enabled)
        end
    end
    ns.LayoutProcs()
    ns.UpdateUsableProcs()
end

function ns.LayoutProcs()
    if InCombatLockdown() or not ns.db then return end
    local list = EnabledProcs()
    local size = ns.db.procSize
    local count = math.max(#list, 1)
    ns.procAnchor:SetSize(ns.ClusterDims(count, size, ns.db.spacing, ns.Grow("procs")))
    if ns.AurasAreSecret() then return end -- aura buttons can't be touched while auras are secret
    for index, proc in ipairs(list) do
        local slot = slots[proc.key]
        local b = slot and slot.button
        if b then
            pcall(function()
                b:ClearAllPoints()
                b:SetPoint("CENTER", ns.procAnchor, "CENTER", SlotOffset(index, #list))
                b:SetSize(size, size)
                if b.bar then ApplyShape(b.bar) end
            end)
        end
    end
    ns.UpdateProcPreview()
end

-- While unlocked, show every enabled proc icon so the player can see where they'll appear
function ns.UpdateProcPreview()
    if ns.UpdateUsableProcs then ns.UpdateUsableProcs() end -- Execute steps aside while moving frames
    for _, t in ipairs(previews) do t:Hide() end
    if ns.UpdateArcPreview then ns.UpdateArcPreview() end
    if not ns.unlocked or not ns.db then return end
    local list = EnabledProcs()
    local size = ns.db.procSize
    for index, proc in ipairs(list) do
        local t = previews[index]
        if not t then
            t = ns.procAnchor:CreateTexture(nil, "ARTWORK")
            previews[index] = t
        end
        t:SetTexture(ProcTexture(proc))
        SetRound(ns.procAnchor, t, true, ROUND_INSET) -- round, like the real icons
        t:SetTexCoord(unpack(ICON_CROP)) -- same trim as the real icons, so the preview matches
        t:SetSize(size, size)
        t:ClearAllPoints()
        t:SetPoint("CENTER", ns.procAnchor, "CENTER", SlotOffset(index, #list))
        t:SetAlpha(0.8)
        t:Show()
    end
end

---------------------------------------------------------------------------
-- Custom proc sounds
-- C_UnitAuras.AddAuraSound makes the game itself play a sound when an aura
-- appears, so it works in combat even though addons can't see auras then.
---------------------------------------------------------------------------
local activeSounds = {}  -- list of aura sound IDs we registered
local appliedMutes = {}  -- sound file IDs we muted

-- The sounds every proc can pick from: ns.PROC_SOUNDS in Data.lua
-- "Blizzard sound" plus every shared sound this client can play
function ns.AllProcSounds()
    local list = {}
    for _, snd in ipairs(ns.PROC_SOUNDS) do
        if snd.key == "blizzard" or ns.SoundAvailable(snd) then list[#list + 1] = snd end
    end
    return list
end

local function SoundChoice(procKey)
    local key = ns.db.procSounds[procKey] or "blizzard"
    for _, snd in ipairs(ns.AllProcSounds()) do
        if snd.key == key then return snd end
    end
    return ns.PROC_SOUNDS[1] -- the chosen sound was removed: Blizzard sound
end
ns.ProcSoundChoice = SoundChoice

function ns.SetProcSound(procKey, soundKey)
    ns.db.procSounds[procKey] = soundKey
    ns.ApplyProcSounds()
end

function ns.PreviewProcSound(procKey)
    if not ns.PlaySoundEntry(SoundChoice(procKey)) then
        ns.Print("Blizzard sound selected: the game plays its own sound when the proc happens.")
    end
end

local function CanUseAuraSounds()
    return C_UnitAuras and C_UnitAuras.AddAuraSound and Enum.UnitAuraSoundTrigger ~= nil
end

function ns.ApplyProcSounds()
    if not ns.db then return end
    ns.RunOutOfCombat("procsounds", function()
        if CanUseAuraSounds() then
            for _, id in ipairs(activeSounds) do pcall(C_UnitAuras.RemoveAuraSound, id) end
        end
        wipe(activeSounds)

        local anyCustom = false
        for _, proc in ipairs(ns.PROCS[ns.playerClass] or {}) do
            local choice = SoundChoice(proc.key)
            if choice and (choice.file or choice.kit) and ns.ProcActive(proc.key) then
                anyCustom = true
                if CanUseAuraSounds() then
                    for _, auraID in ipairs(proc.auras) do
                        -- A game sound (a FileDataID number): try the ID field first, then the path field
                        -- A game sound kit: try the kit field (whether Forever takes it is unchecked)
                        local tries
                        if choice.kit then
                            tries = { { soundKitID = SOUNDKIT and SOUNDKIT[choice.kit] } }
                        elseif type(choice.file) == "number" then
                            tries = { { soundFileID = choice.file }, { soundFileName = choice.file } }
                        else
                            tries = { { soundFileName = choice.file } }
                        end
                        for _, t in ipairs(tries) do
                            t.unitToken, t.spellID = "player", auraID
                            local ok, soundID = pcall(C_UnitAuras.AddAuraSound, Enum.UnitAuraSoundTrigger.Added, t)
                            if ok and soundID then activeSounds[#activeSounds + 1] = soundID; break end
                        end
                    end
                end
            end
        end

        -- Silence the game's own sound(s) only while a custom sound is in use
        for id in pairs(appliedMutes) do
            if not (anyCustom and ns.db.mutedSounds[id]) then
                UnmuteSoundFile(id)
                appliedMutes[id] = nil
            end
        end
        if anyCustom then
            for id in pairs(ns.db.mutedSounds) do
                if not appliedMutes[id] then
                    MuteSoundFile(id)
                    appliedMutes[id] = true
                end
            end
        end
    end)
end

---------------------------------------------------------------------------
-- "Usable" procs (Execute): shown while the game says the spell can be cast. Target health is
-- hidden from addons, but usability isn't (the action bar uses it): Execute only becomes usable
-- when the target is low. Updated on events only (target, its health, your power, usability).
---------------------------------------------------------------------------
local usableState = {} -- key -> "usable" | "nopower" | "hidden" | "secret" | "secret-alpha" | "glow"
local overlayGlow = {} -- spell names the game is glowing on the action bar right now

local USABLE_HOLD, USABLE_FADE = 1.5, 2.5 -- seconds shown at full strength, then fading out

function ns.CreateUsableProcButton(proc)
    local b = CreateFrame("Frame", nil, ns.procAnchor, "ForeverBuffsAndProcsAuraButtonTemplate")
    b:SetFrameStrata("MEDIUM")
    b:EnableMouse(false)
    b.bar:Show() -- no AuraContainer here: we show and hide the whole button
    b.bar.icon:SetTexture(ProcTexture(proc))
    ApplyShape(b.bar)
    if ns.AttachArcs then ns.AttachArcs(b.bar, proc) end -- fade with the icon
    -- Shows, holds a moment, then fades away (so it isn't in the way until the mob dies)
    local fade = b.bar:CreateAnimationGroup()
    local a = fade:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0)
    a:SetStartDelay(USABLE_HOLD)
    a:SetDuration(USABLE_FADE)
    if fade.SetToFinalAlpha then fade:SetToFinalAlpha(true) end
    fade:SetScript("OnFinished", function()
        b.faded = true
        b:Hide()
        b.bar:SetAlpha(1)
    end)
    b.fade = fade
    b.episode, b.faded = false, false -- not shown yet in this "episode"
    b:Hide()
    b.usableProc = proc
    return b
end

-- Greyed icon (not enough power) gets greyed arcs too
local function Desat(b, grey)
    b.bar.icon:SetDesaturated(grey)
    if ns.SetArcsDesaturated then ns.SetArcsDesaturated(b.bar, grey) end
end

local function IsUsable(spellID)
    local name = ns.SpellName(spellID)
    local fn = (C_Spell and C_Spell.IsSpellUsable) or IsUsableSpell
    if not fn then return nil end
    local ok, usable, noPower = pcall(fn, name or spellID)
    if not ok then return nil end
    return usable, noPower
end

function ns.UpdateUsableProcs()
    if not ns.db then return end
    for key, slot in pairs(slots) do
        local proc, b = slot.proc, slot.button
        if proc.usable and b then
            local state = "hidden"
            local name = ns.SpellName(proc.usable)
            local hasTarget = UnitExists and UnitExists("target") and UnitCanAttack and UnitCanAttack("player", "target")
                and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("target"))
            if ns.ProcActive(key) and not ns.unlocked and hasTarget and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
                if overlayGlow[name or ""] then
                    state = "glow"
                else
                    local usable, noPower = IsUsable(proc.usable)
                    if ns.IsSecret(usable) then
                        state = b.SetAlphaFromBoolean and "secret-alpha" or "secret"
                    elseif usable then
                        state = "usable"
                    elseif noPower and not ns.IsSecret(noPower) then
                        state = "nopower"
                    end
                end
            end
            usableState[key] = state
            local bright = state == "usable" or state == "glow"
            if state == "secret-alpha" then
                -- In combat the answer may be hidden from us: let the game set the alpha from it.
                -- (No fade here: we can't tell when it became usable.)
                local usable = IsUsable(proc.usable)
                b.fade:Stop(); b.bar:SetAlpha(1); b.episode = false
                b:Show()
                pcall(b.SetAlphaFromBoolean, b, usable, 1, 0)
                Desat(b, false)
            elseif bright or state == "nopower" then
                -- One show per "episode". Low-health spells (Execute) appear, hold, fade, and stay
                -- away until they stop being usable; reaction spells (Revenge, Riposte) stay up while
                -- usable. Greyed first (not enough power), then bright again once castable.
                local level = bright and "bright" or "grey"
                if not b.episode or (b.episode == "grey" and bright) then
                    b.episode, b.faded = level, false
                    b.fade:Stop()
                    b.bar:SetAlpha(1)
                    b:SetAlpha(1)
                    Desat(b, not bright)
                    b:Show()
                    if proc.lowHealth then b.fade:Play() end
                    if bright then
                        local choice = SoundChoice(key)
                        ns.PlaySoundEntry(choice)
                    end
                elseif b.faded then
                    b:Hide()
                elseif not bright then
                    Desat(b, true) -- castable before, short on power now
                elseif not proc.lowHealth then
                    Desat(b, false)
                end
            else
                b.fade:Stop(); b.bar:SetAlpha(1)
                b.episode, b.faded = false, false
                b:Hide()
            end
            if b.bar.ring and b.bar.ring.pulse then
                if ns.db.procGlow and not ns.ArcsOnly() and b:IsShown() and (bright or state == "secret-alpha") then b.bar.ring.pulse:Play() else b.bar.ring.pulse:Stop() end
            end
        end
    end
end

function ns.DescribeUsableProc(key)
    local s = usableState[key] or "not checked yet"
    local why = {
        usable = "SHOWN (usable)", glow = "SHOWN (the game's own glow)", nopower = "SHOWN greyed (in range, not enough power)",
        hidden = "hidden (not usable, no target, or off)", secret = "can't tell: usability is hidden in combat on this client",
        ["secret-alpha"] = "shown by the game (usability hidden from addons, alpha set from it)",
    }
    return why[s] or s
end

do
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "SPELL_UPDATE_USABLE", "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
        "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" }) do pcall(f.RegisterEvent, f, e) end
    pcall(f.RegisterUnitEvent, f, "UNIT_HEALTH", "target")
    pcall(f.RegisterUnitEvent, f, "UNIT_POWER_FREQUENT", "player")
    f:SetScript("OnEvent", function(_, event, arg)
        if not next(slots) then return end
        if event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
            local name = not ns.IsSecret(arg) and arg and ns.SpellName(arg)
            if name then overlayGlow[name] = event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or nil end
        end
        ns.UpdateUsableProcs()
    end)
end

function ns.DescribeProcSounds()
    if not CanUseAuraSounds() then return "C_UnitAuras.AddAuraSound not available" end
    local n = 0
    for _ in pairs(appliedMutes) do n = n + 1 end
    return ("%d registered, %d muted file(s)"):format(#activeSounds, n)
end
