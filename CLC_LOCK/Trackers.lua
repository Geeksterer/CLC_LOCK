local addonName, ns = ...
if not ns.isWarlock then return end

local Trackers = {}
ns.Trackers = Trackers

local GetTime = GetTime
local GetSpellInfo = GetSpellInfo
local GetSpellCooldown = GetSpellCooldown
local UnitBuff = UnitBuff
local UnitDebuff = UnitDebuff
local UnitExists = UnitExists
local UnitIsDead = UnitIsDead
local UnitCanAttack = UnitCanAttack
local UnitHealth = UnitHealth
local UnitHealthMax = UnitHealthMax
local UnitPower = UnitPower
local UnitPowerMax = UnitPowerMax
local UnitCastingInfo = UnitCastingInfo
local UnitChannelInfo = UnitChannelInfo
local GetInventoryItemCooldown = GetInventoryItemCooldown
local GetInventoryItemTexture = GetInventoryItemTexture
local GetItemCount = GetItemCount
local GetItemCooldown = GetItemCooldown
local InCombatLockdown = InCombatLockdown

-- Localized 3.3.5a spell names & icons cached once via GetSpellInfo
local function SpellMeta(spellID)
    local name, _, icon = GetSpellInfo(spellID)
    return {
        id = spellID,
        name = name or "",
        icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
    }
end

local S = {
    -- Core DoTs & Debuffs
    CORRUPTION          = SpellMeta(172),
    IMMOLATE            = SpellMeta(348),
    UNSTABLE_AFFLICTION = SpellMeta(30108),
    HAUNT               = SpellMeta(48181),
    CURSE_DOOM          = SpellMeta(603),
    CURSE_AGONY         = SpellMeta(980),
    CURSE_ELEMENTS      = SpellMeta(1490),
    CURSE_TONGUES       = SpellMeta(1714),
    CURSE_WEAKNESS      = SpellMeta(702),
    SHADOW_MASTERY      = SpellMeta(17800),
    SHADOW_EMBRACE      = SpellMeta(32386),
    IMPROVED_SCORCH     = SpellMeta(22959),
    WINTERS_CHILL       = SpellMeta(12579),
    EARTH_AND_MOON      = SpellMeta(48506),
    EBON_PLAGUE         = SpellMeta(51735),

    -- Self Buffs, Procs & Cooldowns
    LIFE_TAP            = SpellMeta(1454),
    LIFE_TAP_BUFF       = SpellMeta(63321),
    DECIMATION          = SpellMeta(63167),
    MOLTEN_CORE         = SpellMeta(71165),
    METAMORPHOSIS       = SpellMeta(47241),
    IMMOLATION_AURA     = SpellMeta(50589),
    DEMONIC_EMPOWERMENT = SpellMeta(47193),
    ERADICATION         = SpellMeta(64371),
    SHADOW_TRANCE       = SpellMeta(17941),
    BACKDRAFT           = SpellMeta(54277),
    CONFLAGRATE         = SpellMeta(17962),
    CHAOS_BOLT          = SpellMeta(50796),
    FEL_ARMOR           = SpellMeta(47893),
    SHADOWFLAME         = SpellMeta(47897),

    -- Engineering Gloves & Potions
    HYPERSPEED          = SpellMeta(54758),
    WILD_MAGIC_BUFF     = SpellMeta(53909),
    SPEED_BUFF          = SpellMeta(53908),

    -- Racials (Orc / Troll / Blood Elf)
    BLOOD_FURY          = SpellMeta(33702),
    BERSERKING          = SpellMeta(26297),
    ARCANE_TORRENT      = SpellMeta(28730),
}
ns.Spells = S

local POTION_ITEMS = {
    WILD_MAGIC = { itemID = 40212, buff = S.WILD_MAGIC_BUFF },
    SPEED      = { itemID = 40211, buff = S.SPEED_BUFF },
}

-- Detect player's usable DPS racial once
local _, playerRace = UnitRace("player")
local PLAYER_RACIAL = nil
if playerRace == "Orc" then
    PLAYER_RACIAL = S.BLOOD_FURY
elseif playerRace == "Troll" then
    PLAYER_RACIAL = S.BERSERKING
elseif playerRace == "BloodElf" then
    PLAYER_RACIAL = S.ARCANE_TORRENT
end

-- Shared combat state snapshot (read by both Trackers UI and Stage 3 Rotation Engines)
ns.state = {
    now = 0,
    inCombat = false,
    hasHostileTarget = false,
    targetHP = 100,
    needsShadowMastery = false,
    isBoss = false,
    isEncounterAdd = false,
    mana = 0,
    manaMax = 1,
    manaPct = 100,
    castingSpell = nil,
    castEnd = 0,
    castRemaining = 0,
    isChanneling = false,
    gcdRemaining = 0,
    potionLockedInCombat = false,
    playerBuffs = {},
    myDebuffs = {},
    anyDebuffs = {},
}

local function WipeTable(t)
    for k in pairs(t) do
        t[k] = nil
    end
end

-- Query spell cooldown safely in 3.3.5a using localized spell name
function Trackers:GetSpellCD(spellName)
    if not spellName or spellName == "" then
        return 0, 0, 0
    end
    local start, duration, enabled = GetSpellCooldown(spellName)
    if not start or start == 0 or not duration or duration <= 0 or enabled == 0 then
        return 0, 0, 0
    end
    local rem = (start + duration) - GetTime()
    if rem < 0 then rem = 0 end
    return rem, start, duration
end

-- Single-pass aura & unit state capture
function Trackers:RefreshState()
    local st = ns.state
    local now = GetTime()
    st.now = now
    st.inCombat = InCombatLockdown() and true or false

    -- Player mana
    local mana = UnitPower("player", 0) or 0
    local manaMax = UnitPowerMax("player", 0) or 1
    if manaMax <= 0 then manaMax = 1 end
    st.mana = mana
    st.manaMax = manaMax
    st.manaPct = (mana / manaMax) * 100

    -- Active cast / channel projection (crucial for Stage 3 spell-weaving)
    local cName, _, _, _, _, cEnd = UnitCastingInfo("player")
    if cName and cEnd then
        st.castingSpell = cName
        st.castEnd = cEnd / 1000
        st.castRemaining = st.castEnd - now
        if st.castRemaining < 0 then st.castRemaining = 0 end
        st.isChanneling = false
    else
        local chName, _, _, _, _, chEnd = UnitChannelInfo("player")
        if chName and chEnd then
            st.castingSpell = chName
            st.castEnd = chEnd / 1000
            st.castRemaining = st.castEnd - now
            if st.castRemaining < 0 then st.castRemaining = 0 end
            st.isChanneling = true
        else
            st.castingSpell = nil
            st.castEnd = 0
            st.castRemaining = 0
            st.isChanneling = false
        end
    end

    -- GCD check via Life Tap (baseline instant spell)
    local gcdRem = self:GetSpellCD(S.LIFE_TAP.name)
    st.gcdRemaining = (gcdRem <= 1.6) and gcdRem or 0

    -- Scan player buffs once
    WipeTable(st.playerBuffs)
    for i = 1, 40 do
        local name, _, icon, count, _, duration, expTime, _, _, _, spellId = UnitBuff("player", i)
        if not name then break end
        local rem = (expTime and expTime > 0) and (expTime - now) or 0
        if rem < 0 then rem = 0 end
        local entry = {
            name = name,
            icon = icon,
            count = count or 0,
            duration = duration or 0,
            expirationTime = expTime or 0,
            remaining = rem,
            spellId = spellId,
        }
        st.playerBuffs[name] = entry
        if spellId then
            st.playerBuffs[spellId] = entry
        end
    end

    -- Scan target state & debuffs once
    WipeTable(st.myDebuffs)
    WipeTable(st.anyDebuffs)

    local hostile = UnitExists("target") and not UnitIsDead("target") and UnitCanAttack("player", "target")
    st.hasHostileTarget = hostile and true or false

    if hostile then
        local hp = UnitHealth("target") or 0
        local hpMax = UnitHealthMax("target") or 1
        if hpMax <= 0 then hpMax = 1 end
        st.targetHP = (hp / hpMax) * 100

        st.isBoss = ns.BossDetect:IsBossUnit("target")
        st.isEncounterAdd = ns.BossDetect:IsEncounterAddUnit("target")
        st.needsShadowMastery = st.isBoss or st.isEncounterAdd

        for i = 1, 40 do
            local name, _, icon, count, _, duration, expTime, caster, _, _, spellId = UnitDebuff("target", i)
            if not name then break end
            local rem = (expTime and expTime > 0) and (expTime - now) or 0
            if rem < 0 then rem = 0 end
            local entry = {
                name = name,
                icon = icon,
                count = count or 0,
                duration = duration or 0,
                expirationTime = expTime or 0,
                remaining = rem,
                caster = caster,
                spellId = spellId,
            }

            if not st.anyDebuffs[name] or rem > st.anyDebuffs[name].remaining then
                st.anyDebuffs[name] = entry
            end
            if spellId and (not st.anyDebuffs[spellId] or rem > st.anyDebuffs[spellId].remaining) then
                st.anyDebuffs[spellId] = entry
            end

            if caster == "player" then
                st.myDebuffs[name] = entry
                if spellId then
                    st.myDebuffs[spellId] = entry
                end
            end
        end
    else
        st.targetHP = 100
        st.isBoss = false
        st.isEncounterAdd = false
        st.needsShadowMastery = false
    end

    return st
end

-- Unified Life Tap Glyph buff lookup (Spell ID 63321 first, then localized name)
function Trackers:GetLifeTapBuff()
    local buffs = ns.state.playerBuffs
    return buffs[63321] or buffs[S.LIFE_TAP_BUFF.name] or buffs[S.LIFE_TAP.name]
end

-- Helper: resolve preferred Curse spell metadata for the active spec
local function GetPreferredCurseSpell()
    local pref = ns.db.preferredCurse and ns.db.preferredCurse[ns.spec] or "DOOM"
    if pref == "AGONY" then
        return S.CURSE_AGONY
    elseif pref == "ELEMENTS" then
        return S.CURSE_ELEMENTS
    else
        return S.CURSE_DOOM
    end
end

-- Helper: evaluate a single tracker key -> (icon, remaining, stacks, isActive, flashMode, cdStart, cdDur)
function Trackers:EvaluateTracker(key)
    if not key or key == "NONE" then
        return nil
    end

    local st = ns.state
    local spec = ns.spec or "DEMONOLOGY"
    local demoBurn = (spec == "DEMONOLOGY") and st.hasHostileTarget and (st.targetHP < (ns.db.demoBurnCutoff or 20))

    -- === TARGET DEBUFFS ===

    if key == "CORRUPTION" then
        local d = st.myDebuffs[S.CORRUPTION.name]
        if d then
            local flash = nil
            if spec == "AFFLICTION" and d.remaining <= (ns.db.affliCorruptionDanger or 4) then
                flash = "URGENT"
            elseif spec == "DEMONOLOGY" and not demoBurn and d.remaining <= 2.0 then
                flash = "READY"
            end
            return S.CORRUPTION.icon, d.remaining, 0, true, flash, d.expirationTime - d.duration, d.duration
        else
            local flash = nil
            if st.inCombat and st.hasHostileTarget then
                if spec == "AFFLICTION" then
                    flash = "URGENT"
                elseif spec == "DEMONOLOGY" and not demoBurn then
                    flash = "READY"
                end
            end
            return S.CORRUPTION.icon, 0, 0, false, flash, 0, 0
        end

    elseif key == "IMMOLATE" then
        local d = st.myDebuffs[S.IMMOLATE.name]
        if d then
            local flash = (not demoBurn and d.remaining <= 2.0) and "READY" or nil
            return S.IMMOLATE.icon, d.remaining, 0, true, flash, d.expirationTime - d.duration, d.duration
        else
            local flash = (st.inCombat and st.hasHostileTarget and not demoBurn and spec ~= "AFFLICTION") and "READY" or nil
            return S.IMMOLATE.icon, 0, 0, false, flash, 0, 0
        end

    elseif key == "UNSTABLE_AFFLICTION" then
        local d = st.myDebuffs[S.UNSTABLE_AFFLICTION.name]
        if d then
            local flash = (d.remaining <= 2.0) and "READY" or nil
            return S.UNSTABLE_AFFLICTION.icon, d.remaining, 0, true, flash, d.expirationTime - d.duration, d.duration
        else
            local flash = (st.inCombat and st.hasHostileTarget and spec == "AFFLICTION") and "READY" or nil
            return S.UNSTABLE_AFFLICTION.icon, 0, 0, false, flash, 0, 0
        end

    elseif key == "HAUNT" then
        local d = st.myDebuffs[S.HAUNT.name]
        local refreshCut = ns.db.affliHauntRefresh or 3
        if d then
            local flash = (d.remaining <= refreshCut) and "URGENT" or nil
            return S.HAUNT.icon, d.remaining, 0, true, flash, d.expirationTime - d.duration, d.duration
        else
            local flash = (st.inCombat and st.hasHostileTarget and spec == "AFFLICTION") and "URGENT" or nil
            return S.HAUNT.icon, 0, 0, false, flash, 0, 0
        end

    elseif key == "SHADOW_EMBRACE" then
        local d = st.myDebuffs[S.SHADOW_EMBRACE.name]
        if d then
            local flash = (d.remaining <= 3.5) and "URGENT" or nil
            return S.SHADOW_EMBRACE.icon, d.remaining, d.count, true, flash, d.expirationTime - d.duration, d.duration
        else
            return S.SHADOW_EMBRACE.icon, 0, 0, false, nil, 0, 0
        end

    elseif key == "SHADOW_MASTERY" then
        local threshold = ns.db.shadowMasteryThreshold or 10
        local sm = st.anyDebuffs[S.SHADOW_MASTERY.name]

        local activeCrit = sm
        if ns.db.respectMageCrit then
            local scorch = st.anyDebuffs[S.IMPROVED_SCORCH.name]
            local chill = st.anyDebuffs[S.WINTERS_CHILL.name]
            if scorch and (not activeCrit or scorch.remaining > activeCrit.remaining) then
                activeCrit = scorch
            end
            if chill and (not activeCrit or chill.remaining > activeCrit.remaining) then
                activeCrit = chill
            end
        end

        if activeCrit then
            local flash = nil
            if st.needsShadowMastery and activeCrit.remaining < threshold then
                flash = "URGENT"
            end
            return activeCrit.icon or S.SHADOW_MASTERY.icon, activeCrit.remaining, activeCrit.count, true, flash,
                activeCrit.expirationTime - activeCrit.duration, activeCrit.duration
        else
            local flash = st.needsShadowMastery and "URGENT" or nil
            return S.SHADOW_MASTERY.icon, 0, 0, false, flash, 0, 0
        end

    elseif key == "CURSE" then
        local prefSpell = GetPreferredCurseSpell()
        local d = st.myDebuffs[S.CURSE_DOOM.name]
            or st.myDebuffs[S.CURSE_AGONY.name]
            or st.anyDebuffs[S.CURSE_ELEMENTS.name]
            or st.myDebuffs[S.CURSE_TONGUES.name]
            or st.myDebuffs[S.CURSE_WEAKNESS.name]

        if not d and prefSpell == S.CURSE_ELEMENTS then
            d = st.anyDebuffs[S.EARTH_AND_MOON.name] or st.anyDebuffs[S.EBON_PLAGUE.name]
        end

        if d then
            local flash = nil
            if not demoBurn and d.remaining <= 2.0 then
                if prefSpell ~= S.CURSE_DOOM or (st.isBoss and st.targetHP > 35) then
                    flash = "READY"
                end
            end
            return d.icon, d.remaining, 0, true, flash, d.expirationTime - d.duration, d.duration
        else
            if prefSpell == S.CURSE_DOOM then
                local cdRem, cdStart, cdDur = self:GetSpellCD(S.CURSE_DOOM.name)
                if cdDur and cdDur > 1.6 and cdRem > 0.1 then
                    return prefSpell.icon, cdRem, 0, false, nil, cdStart, cdDur
                end
                local flash = nil
                if st.inCombat and st.hasHostileTarget and st.isBoss and st.targetHP > 35 then
                    flash = "READY"
                end
                return prefSpell.icon, 0, 0, false, flash, 0, 0
            end

            local flash = nil
            if st.inCombat and st.hasHostileTarget then
                if not demoBurn or prefSpell == S.CURSE_ELEMENTS then
                    flash = "READY"
                end
            end
            return prefSpell.icon, 0, 0, false, flash, 0, 0
        end

    elseif key == "CURSE_DOOM" then
        local d = st.myDebuffs[S.CURSE_DOOM.name]
        if d then
            return S.CURSE_DOOM.icon, d.remaining, 0, true, nil, d.expirationTime - d.duration, d.duration
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.CURSE_DOOM.name)
        if cdDur and cdDur > 1.6 and cdRem > 0.1 then
            return S.CURSE_DOOM.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        local flash = (st.inCombat and st.hasHostileTarget and st.isBoss and st.targetHP > 35) and "READY" or nil
        return S.CURSE_DOOM.icon, 0, 0, false, flash, 0, 0

    elseif key == "CURSE_AGONY" then
        local d = st.myDebuffs[S.CURSE_AGONY.name]
        if d then
            return S.CURSE_AGONY.icon, d.remaining, 0, true, nil, d.expirationTime - d.duration, d.duration
        end
        return S.CURSE_AGONY.icon, 0, 0, false, nil, 0, 0

    elseif key == "CURSE_ELEMENTS" then
        local d = st.anyDebuffs[S.CURSE_ELEMENTS.name]
            or st.anyDebuffs[S.EARTH_AND_MOON.name]
            or st.anyDebuffs[S.EBON_PLAGUE.name]
        if d then
            return d.icon, d.remaining, 0, true, nil, d.expirationTime - d.duration, d.duration
        end
        return S.CURSE_ELEMENTS.icon, 0, 0, false, (st.inCombat and st.hasHostileTarget) and "READY" or nil, 0, 0

    -- === SELF BUFFS & PROCS ===

    elseif key == "LIFE_TAP" then
        local b = self:GetLifeTapBuff()
        local refreshCut = ns.db.lifeTapRefresh or 5
        if b then
            local flash = (b.remaining <= refreshCut) and "READY" or nil
            return S.LIFE_TAP.icon, b.remaining, 0, true, flash, b.expirationTime - b.duration, b.duration
        else
            local flash = (st.inCombat or st.manaPct <= (ns.db.manaThreshold or 25)) and "READY" or nil
            return S.LIFE_TAP.icon, 0, 0, false, flash, 0, 0
        end

    elseif key == "DECIMATION" then
        local b = st.playerBuffs[S.DECIMATION.name]
        if b then
            return S.DECIMATION.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        return S.DECIMATION.icon, 0, 0, false, nil, 0, 0

    elseif key == "MOLTEN_CORE" then
        local b = st.playerBuffs[S.MOLTEN_CORE.name]
        if b then
            return S.MOLTEN_CORE.icon, b.remaining, b.count, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        return S.MOLTEN_CORE.icon, 0, 0, false, nil, 0, 0

    elseif key == "ERADICATION" then
        local b = st.playerBuffs[S.ERADICATION.name]
        if b then
            return S.ERADICATION.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        return S.ERADICATION.icon, 0, 0, false, nil, 0, 0

    elseif key == "SHADOW_TRANCE" then
        local b = st.playerBuffs[S.SHADOW_TRANCE.name]
        if b then
            return S.SHADOW_TRANCE.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        return S.SHADOW_TRANCE.icon, 0, 0, false, nil, 0, 0

    elseif key == "BACKDRAFT" then
        local b = st.playerBuffs[S.BACKDRAFT.name]
        if b then
            return S.BACKDRAFT.icon, b.remaining, b.count, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        return S.BACKDRAFT.icon, 0, 0, false, nil, 0, 0

    elseif key == "FEL_ARMOR" then
        local b = st.playerBuffs[S.FEL_ARMOR.name]
        if b then
            return S.FEL_ARMOR.icon, b.remaining, 0, true, nil, 0, 0
        end
        return S.FEL_ARMOR.icon, 0, 0, false, "URGENT", 0, 0

    -- === COOLDOWNS & HYBRID BUFFS ===

    elseif key == "METAMORPHOSIS" then
        local b = st.playerBuffs[S.METAMORPHOSIS.name]
        if b then
            return S.METAMORPHOSIS.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.METAMORPHOSIS.name)
        if cdRem > 1.5 then
            return S.METAMORPHOSIS.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        local flash = (st.inCombat and st.isBoss) and "READY" or nil
        return S.METAMORPHOSIS.icon, 0, 0, true, flash, 0, 0

    elseif key == "IMMOLATION_AURA" then
        local b = st.playerBuffs[S.IMMOLATION_AURA.name]
        if b then
            return S.IMMOLATION_AURA.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.IMMOLATION_AURA.name)
        if cdRem > 1.5 then
            return S.IMMOLATION_AURA.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        local inMeta = st.playerBuffs[S.METAMORPHOSIS.name] ~= nil
        return S.IMMOLATION_AURA.icon, 0, 0, inMeta, inMeta and "READY" or nil, 0, 0

    elseif key == "DEMONIC_EMPOWERMENT" then
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.DEMONIC_EMPOWERMENT.name)
        if cdRem > 1.5 then
            return S.DEMONIC_EMPOWERMENT.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.DEMONIC_EMPOWERMENT.icon, 0, 0, true, nil, 0, 0

    elseif key == "CONFLAGRATE" then
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.CONFLAGRATE.name)
        if cdRem > 1.5 then
            return S.CONFLAGRATE.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        local hasImmo = st.myDebuffs[S.IMMOLATE.name] ~= nil
        return S.CONFLAGRATE.icon, 0, 0, hasImmo, (hasImmo and st.inCombat) and "READY" or nil, 0, 0

    elseif key == "CHAOS_BOLT" then
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.CHAOS_BOLT.name)
        if cdRem > 1.5 then
            return S.CHAOS_BOLT.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.CHAOS_BOLT.icon, 0, 0, true, (st.inCombat and st.hasHostileTarget) and "READY" or nil, 0, 0

    elseif key == "ENG_GLOVES" then
        local b = st.playerBuffs[S.HYPERSPEED.name]
        if b then
            return S.HYPERSPEED.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        local start, duration, enabled = GetInventoryItemCooldown("player", 10)
        local icon = S.HYPERSPEED.icon
        if enabled == 0 then
            return icon, 0, 0, false, nil, 0, 0
        end
        if start and start > 0 and duration and duration > 1.5 then
            local rem = (start + duration) - st.now
            if rem > 0 then
                return icon, rem, 0, false, nil, start, duration
            end
        end
        return icon, 0, 0, true, (st.inCombat and st.isBoss) and "READY" or nil, 0, 0

    elseif key == "POTION" then
        local choice = POTION_ITEMS[ns.db.potionChoice] or POTION_ITEMS.WILD_MAGIC
        local count = GetItemCount(choice.itemID) or 0
        local b = st.playerBuffs[choice.buff.name]

        if b then
            return choice.buff.icon, b.remaining, count, true, "PROC", b.expirationTime - b.duration, b.duration
        end

        local start, duration = GetItemCooldown(choice.itemID)
        if start and start > 0 and duration and duration > 1.5 then
            local rem = (start + duration) - st.now
            if rem > 0 then
                return choice.buff.icon, rem, count, false, nil, start, duration
            end
        end

        local available = (count > 0) and (not st.potionLockedInCombat)
        return choice.buff.icon, 0, count, available, nil, 0, 0

    elseif key == "TRINKET_1" or key == "TRINKET_2" then
        local slotID = (key == "TRINKET_1") and 13 or 14
        local icon = GetInventoryItemTexture("player", slotID) or "Interface\\Icons\\INV_Misc_QuestionMark"
        local start, duration, enabled = GetInventoryItemCooldown("player", slotID)
        if enabled == 0 then
            return icon, 0, 0, false, nil, 0, 0
        end
        if start and start > 0 and duration and duration > 1.5 then
            local rem = (start + duration) - st.now
            if rem > 0 then
                return icon, rem, 0, false, nil, start, duration
            end
        end
        return icon, 0, 0, true, nil, 0, 0

    elseif key == "RACIAL" then
        if not PLAYER_RACIAL then return nil end
        local b = st.playerBuffs[PLAYER_RACIAL.name]
        if b then
            return PLAYER_RACIAL.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(PLAYER_RACIAL.name)
        if cdRem > 1.5 then
            return PLAYER_RACIAL.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return PLAYER_RACIAL.icon, 0, 0, true, nil, 0, 0
    end

    return nil
end

-- Called every 0.08s by Core.lua (and immediately on target swap)
function Trackers:Update()
    self:RefreshState()

    if ns.testMode or not ns.UI or not ns.UI.frame or not ns.UI.frame:IsShown() then
        return
    end

    local specSlots = ns.db.trackers and ns.db.trackers[ns.spec]
    if not specSlots then return end

    for i = 1, 12 do
        local key = specSlots[i]
        if key and key ~= "NONE" then
            local icon, rem, stacks, isActive, flash, cdStart, cdDur = self:EvaluateTracker(key)
            ns.UI:SetTrackerSlot(i, icon, rem, stacks, isActive, flash, cdStart, cdDur)
        else
            ns.UI:SetTrackerSlot(i, nil)
        end
    end
end

-- Track 1-potion-per-combat lockout and instant refresh on target change
local tFrame = CreateFrame("Frame", "CLC_LOCK_TrackerEvents")
tFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
tFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
tFrame:RegisterEvent("PLAYER_TARGET_CHANGED")

tFrame:SetScript("OnEvent", function(_, event, unit, spellName)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if unit == "player" and InCombatLockdown() then
            if spellName == S.WILD_MAGIC_BUFF.name or spellName == S.SPEED_BUFF.name then
                ns.state.potionLockedInCombat = true
            end
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.state.potionLockedInCombat = false
    elseif event == "PLAYER_TARGET_CHANGED" then
        if not ns.testMode then
            Trackers:Update()
        end
    end
end)
