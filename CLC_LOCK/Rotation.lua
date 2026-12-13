local addonName, ns = ...
if not ns.isWarlock then return end

local Rotation = {}
ns.Rotation = Rotation
Rotation.engines = {}
Rotation.lastQueue = {}

local GetTime = GetTime
local GetSpellInfo = GetSpellInfo
local GetNumTalents = GetNumTalents
local GetTalentInfo = GetTalentInfo
local UnitGUID = UnitGUID
local UnitCastingInfo = UnitCastingInfo
local UnitChannelInfo = UnitChannelInfo
local max = math.max

local AOE_GRACE_SECONDS = 4.5

local function SpellMeta(spellID, tag, isHardCast)
    local name, _, icon = GetSpellInfo(spellID)
    return {
        id = spellID,
        name = name or "",
        icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
        tag = tag or "",
        isHardCast = isHardCast and true or false,
    }
end

-- Core rotational spell catalog (localized names + icons via GetSpellInfo)
local RS = {
    SHADOW_BOLT         = SpellMeta(686,   "SB",   true),
    SOUL_FIRE           = SpellMeta(6353,  "SF",   true),
    INCINERATE          = SpellMeta(29722, "INC",  true),
    DRAIN_SOUL          = SpellMeta(1120,  "DS",   true),
    IMMOLATE            = SpellMeta(348,   "IMM",  true),
    UNSTABLE_AFFLICTION = SpellMeta(30108, "UA",   true),
    HAUNT               = SpellMeta(48181, "HNT",  true),
    CHAOS_BOLT          = SpellMeta(50796, "CB",   true),

    CORRUPTION          = SpellMeta(172,   "COR",  false),
    CURSE_DOOM          = SpellMeta(603,   "DOOM", false),
    CURSE_AGONY         = SpellMeta(980,   "COA",  false),
    CURSE_ELEMENTS      = SpellMeta(1490,  "COE",  false),
    LIFE_TAP            = SpellMeta(1454,  "LT",   false), -- Glyph buff refresh
    LIFE_TAP_MANA       = SpellMeta(1454,  "MANA", false), -- Low mana recovery
    CONFLAGRATE         = SpellMeta(17962, "CNF",  false),

    -- Off-GCD Cooldowns & Pet Recovery
    DEMONIC_EMPOWERMENT = SpellMeta(47193, "DE",   false),
    FEL_DOMINATION      = SpellMeta(18708, "FD",   false),
    SUMMON_FELGUARD     = SpellMeta(30146, "PET",  true),
    SUMMON_FELHUNTER    = SpellMeta(691,   "PET",  true),
    SUMMON_IMP          = SpellMeta(688,   "PET",  true),

    -- AoE Mode Triggers
    SEED_OF_CORRUPTION  = SpellMeta(27243, "AOE",  true),
    HELLFIRE            = SpellMeta(1949,  "AOE",  true),
    RAIN_OF_FIRE        = SpellMeta(5740,  "AOE",  true),
}
Rotation.Spells = RS

local AOE_TRIGGERS = {
    [RS.SEED_OF_CORRUPTION.name] = RS.SEED_OF_CORRUPTION,
    [RS.HELLFIRE.name]           = RS.HELLFIRE,
    [RS.RAIN_OF_FIRE.name]       = RS.RAIN_OF_FIRE,
}

local SINGLE_TARGET_BREAKERS = {
    [RS.SHADOW_BOLT.name]         = true,
    [RS.SOUL_FIRE.name]           = true,
    [RS.INCINERATE.name]          = true,
    [RS.DRAIN_SOUL.name]          = true,
    [RS.IMMOLATE.name]            = true,
    [RS.UNSTABLE_AFFLICTION.name] = true,
    [RS.HAUNT.name]               = true,
    [RS.CHAOS_BOLT.name]          = true,
    [RS.CORRUPTION.name]          = true,
    [RS.CURSE_DOOM.name]          = true,
    [RS.CURSE_AGONY.name]         = true,
    [RS.CURSE_ELEMENTS.name]      = true,
    [RS.CONFLAGRATE.name]         = true,
}

local ISB_TALENT_NAME = GetSpellInfo(17793) or "Improved Shadow Bolt"
local FEAR_NAME = GetSpellInfo(5782) or "Fear" -- Unmodified 1.5s base cast for exact hasted GCD
Rotation.hasISB = true
Rotation.hasDemonicEmpowerment = false
Rotation.hasFelDom = false
Rotation.hasFelguard = false
Rotation.hasFelhunter = false

Rotation.inFlight = {}
Rotation.doomCastTime = 0
Rotation.aoeModeUntil = 0
Rotation.aoeSpell = nil

local function KnowsSpellMeta(meta)
    return (meta and meta.name and meta.name ~= "" and GetSpellInfo(meta.name) ~= nil) and true or false
end

function Rotation:CheckTalents()
    self.hasDemonicEmpowerment = KnowsSpellMeta(RS.DEMONIC_EMPOWERMENT)
    self.hasFelDom = KnowsSpellMeta(RS.FEL_DOMINATION)
    self.hasFelguard = KnowsSpellMeta(RS.SUMMON_FELGUARD)
    self.hasFelhunter = KnowsSpellMeta(RS.SUMMON_FELHUNTER)

    local activeGroup = (GetActiveTalentGroup and GetActiveTalentGroup(false, false)) or 1
    local num = GetNumTalents(3) or 0
    if num == 0 then
        self.hasISB = true
        return
    end
    for i = 1, num do
        local name, _, _, _, rank = GetTalentInfo(3, i, false, false, activeGroup)
        if name == ISB_TALENT_NAME then
            self.hasISB = (rank and rank > 0) and true or false
            return
        end
    end
    self.hasISB = true
end

function Rotation:GetSpecPetSpell(spec)
    if spec == "DEMONOLOGY" then
        if self.hasFelguard then return RS.SUMMON_FELGUARD end
        if self.hasFelhunter then return RS.SUMMON_FELHUNTER end
        return RS.SUMMON_IMP
    elseif spec == "AFFLICTION" then
        if self.hasFelhunter then return RS.SUMMON_FELHUNTER end
        return RS.SUMMON_IMP
    else
        return RS.SUMMON_IMP
    end
end

function Rotation:GetCastTime(spell)
    if not spell or not spell.name or spell.name == "" then
        return 0
    end
    local _, _, _, _, _, _, castMS = GetSpellInfo(spell.name)
    if castMS and castMS > 0 then
        return castMS / 1000
    end
    return 0
end

function Rotation:GetManaCost(spell)
    if not spell or not spell.name or spell.name == "" then
        return 0
    end
    local _, _, _, cost = GetSpellInfo(spell.name)
    return cost or 0
end

function Rotation:GetGCD()
    if FEAR_NAME and FEAR_NAME ~= "" then
        local _, _, _, _, _, _, castMS = GetSpellInfo(FEAR_NAME)
        if castMS and castMS > 0 then
            local est = castMS / 1000
            if est < 1.0 then est = 1.0 end
            if est > 1.5 then est = 1.5 end
            return est
        end
    end
    return 1.5
end

function Rotation:GetPreferredCurseSpell(spec)
    local pref = ns.db.preferredCurse and ns.db.preferredCurse[spec] or "DOOM"
    if pref == "AGONY" then
        return RS.CURSE_AGONY, "AGONY"
    elseif pref == "ELEMENTS" then
        return RS.CURSE_ELEMENTS, "ELEMENTS"
    else
        return RS.CURSE_DOOM, "DOOM"
    end
end

-- Curse of Doom eligibility: Bosses only (never adds/trash), off CD, and TTD >= 65s (if known)
function Rotation:CanCastCurseOfDoom(sim)
    if not sim.isBoss or sim.doomCD > 0.1 then
        return false
    end
    local minTTD = (ns.BossDetect and ns.BossDetect.COD_MIN_TTD) or 65
    if sim.targetTTD ~= nil then
        local projectedTTD = sim.targetTTD - (sim.timeOffset or 0)
        if projectedTTD < minTTD then
            return false
        end
    end
    return true
end

-- Unified curse resolver across all specs:
-- 1. If the player already has ANY curse active on the target, suggest no curse.
-- 2. If preferred is ELEMENTS: cast CoE if no CoE is up (ignores Ebon Plague / Earth & Moon);
--    if another Warlock already has CoE up, fall back to CoD (Demo/Destro) or Agony (Affli).
-- 3. If CoD is ineligible (not a boss, on CD / missed, or TTD < 65s), suggest no curse.
function Rotation:ResolveCurseAction(sim, spec, isDemoBurn)
    if sim.myCurseRem > 0.1 then
        return nil
    end

    local curseSpell, cursePref = self:GetPreferredCurseSpell(spec)

    if cursePref == "ELEMENTS" then
        if sim.elementsRem <= 0.1 then
            return RS.CURSE_ELEMENTS
        end
        -- Another Warlock already has CoE up: fall back to a DPS curse (unless Demo burn)
        if isDemoBurn then
            return nil
        end
        if spec == "AFFLICTION" then
            return RS.CURSE_AGONY
        end
        if self:CanCastCurseOfDoom(sim) then
            return RS.CURSE_DOOM
        end
        return nil
    end

    if isDemoBurn then
        return nil
    end

    if cursePref == "DOOM" then
        if self:CanCastCurseOfDoom(sim) then
            return RS.CURSE_DOOM
        end
        return nil
    end

    return curseSpell
end

-- Check whether AoE Mode is currently active (Seed of Corruption / Hellfire / Rain of Fire)
function Rotation:IsAoEModeActive(now)
    now = now or GetTime()
    local st = ns.state
    if st.castingSpell and AOE_TRIGGERS[st.castingSpell] then
        self.aoeSpell = AOE_TRIGGERS[st.castingSpell]
        self.aoeModeUntil = now + AOE_GRACE_SECONDS
        st.aoeMode = true
        st.aoeSpell = self.aoeSpell
        return true
    end
    if self.aoeModeUntil and self.aoeModeUntil > now and self.aoeSpell then
        st.aoeMode = true
        st.aoeSpell = self.aoeSpell
        return true
    end
    self.aoeModeUntil = 0
    self.aoeSpell = nil
    st.aoeMode = false
    st.aoeSpell = nil
    return false
end

-- Evaluate critical overrides while AoE Mode is active
function Rotation:PickAoENext(sim, spec)
    local smCut = ns.db.shadowMasteryThreshold or 10
    local ltCut = ns.db.lifeTapRefresh or 5
    local manaCut = ns.db.manaThreshold or 25

    -- 1. Emergency Mana
    if sim.manaPct <= 10 then
        return RS.LIFE_TAP_MANA, "URGENT", "aoe_mana<=10%"
    end

    -- 2. Demonic Empowerment (Demo, off-GCD, when spec'd & enabled)
    if spec == "DEMONOLOGY" and sim.canDemonicEmp and sim.demonicEmpCD <= 0.1 then
        return RS.DEMONIC_EMPOWERMENT, "READY", "aoe_demonic_emp"
    end

    -- 3. Boss Shadow Mastery ONLY (never adds/trash during AoE)
    if sim.isBoss and self.hasISB and sim.shadowMasteryRem < smCut then
        local flash = (sim.shadowMasteryRem <= 4.0) and "URGENT" or "READY"
        return RS.SHADOW_BOLT, flash, "aoe_boss_sm"
    end

    -- 4. Low Mana Recovery
    if sim.manaPct <= manaCut then
        return RS.LIFE_TAP_MANA, "READY", "aoe_mana<=" .. manaCut .. "%"
    end

    -- 5. Life Tap Glyph Buff Refresh
    if sim.lifeTapRem <= ltCut or (sim.inCombat and sim.lifeTapRem <= 0.1) then
        return RS.LIFE_TAP, "READY", "aoe_lt_buff"
    end

    -- Calm AoE standby (no flash)
    return self.aoeSpell or RS.SEED_OF_CORRUPTION, "NONE", "aoe_standby"
end

function Rotation:AdvanceSim(sim, dt)
    if not dt or dt <= 0 then return end
    sim.timeOffset = sim.timeOffset + dt

    local function dec(v)
        v = (v or 0) - dt
        return (v > 0) and v or 0
    end

    sim.corruptionRem    = dec(sim.corruptionRem)
    sim.immolateRem      = dec(sim.immolateRem)
    sim.uaRem            = dec(sim.uaRem)
    sim.hauntRem         = dec(sim.hauntRem)
    sim.hauntCD          = dec(sim.hauntCD)
    sim.shadowEmbraceRem = dec(sim.shadowEmbraceRem)
    sim.shadowMasteryRem = dec(sim.shadowMasteryRem)
    sim.myCurseRem       = dec(sim.myCurseRem)
    sim.realMyCurseRem   = dec(sim.realMyCurseRem)
    sim.doomCD           = dec(sim.doomCD)
    sim.elementsRem      = dec(sim.elementsRem)
    sim.lifeTapRem       = dec(sim.lifeTapRem)
    sim.decimationRem    = dec(sim.decimationRem)
    sim.moltenCoreRem    = dec(sim.moltenCoreRem)
    sim.shadowTranceRem  = dec(sim.shadowTranceRem)
    sim.backdraftRem     = dec(sim.backdraftRem)
    sim.conflagCD        = dec(sim.conflagCD)
    sim.chaosBoltCD      = dec(sim.chaosBoltCD)
    sim.demonicEmpCD     = dec(sim.demonicEmpCD)
    sim.felDomCD         = dec(sim.felDomCD)

    if sim.moltenCoreRem <= 0 then sim.moltenCoreStacks = 0 end
    if sim.backdraftRem <= 0 then sim.backdraftStacks = 0 end
    if sim.shadowEmbraceRem <= 0 then sim.shadowEmbraceStacks = 0 end
end

function Rotation:ApplySpellOutcome(sim, spell, spec, isFromCurrentCast)
    if not spell then return end

    -- Off-GCD abilities: update state without advancing GCD or disturbing lastWasHardCast
    if spell == RS.DEMONIC_EMPOWERMENT then
        sim.demonicEmpCD = 60
        local cost = self:GetManaCost(spell)
        if sim.manaMax > 0 and cost > 0 then
            sim.manaPct = max(0, sim.manaPct - (cost / sim.manaMax) * 100)
        end
        return
    elseif spell == RS.FEL_DOMINATION then
        sim.felDomCD = 180
        sim.hasFelDomBuff = true
        return
    end

    local hadDecimation = (sim.decimationRem > 0.1)
    local castTime = 0
    local gcd = sim.gcd

    if isFromCurrentCast then
        castTime = sim.currentCastRemaining
        self:AdvanceSim(sim, castTime)
    else
        if spell == RS.SHADOW_BOLT and sim.shadowTranceRem > 0 then
            castTime = 0
        elseif spell == RS.DRAIN_SOUL then
            castTime = 2.5
        elseif spell == RS.SUMMON_FELGUARD or spell == RS.SUMMON_FELHUNTER or spell == RS.SUMMON_IMP then
            castTime = self:GetCastTime(spell)
            if sim.hasFelDomBuff and not ns.state.playerBuffs[ns.Spells.FEL_DOMINATION.name] then
                castTime = max(0.5, castTime - 5.5)
            end
        else
            castTime = self:GetCastTime(spell)
            if spell == RS.SOUL_FIRE and sim.decimationRem > 0 and not ns.Trackers:GetDecimationBuff() then
                castTime = castTime * 0.6
            elseif spell == RS.INCINERATE and sim.moltenCoreStacks > 0 and not ns.state.playerBuffs[ns.Spells.MOLTEN_CORE.name] then
                castTime = castTime * 0.7
            end
        end
        local step = max(castTime, gcd)
        self:AdvanceSim(sim, step)
    end

    if spell == RS.LIFE_TAP or spell == RS.LIFE_TAP_MANA then
        sim.manaPct = sim.manaPct + 22
        if sim.manaPct > 100 then sim.manaPct = 100 end
        sim.lifeTapRem = 40
    else
        local cost = self:GetManaCost(spell)
        if sim.manaMax > 0 and cost > 0 then
            sim.manaPct = max(0, sim.manaPct - (cost / sim.manaMax) * 100)
        end
    end

    if spell == RS.SHADOW_BOLT and sim.shadowTranceRem > 0 and not isFromCurrentCast then
        sim.shadowTranceRem = 0
        sim.lastWasHardCast = false
    else
        sim.lastWasHardCast = spell.isHardCast
    end

    if spell == RS.SUMMON_FELGUARD or spell == RS.SUMMON_FELHUNTER or spell == RS.SUMMON_IMP then
        sim.needsPet = false
        sim.hasLivingPet = true
        sim.hasFelDomBuff = false
        sim.canDemonicEmp = (spec == "DEMONOLOGY") and self.hasDemonicEmpowerment and (ns.db.trackDemonicEmpowerment ~= false) and sim.inCombat and sim.hasLivingPet

    elseif spell == RS.SHADOW_BOLT then
        if self.hasISB then
            sim.shadowMasteryRem = 30
        end
        if spec == "AFFLICTION" then
            if sim.corruptionRem > 0 then
                sim.corruptionRem = 18
            end
            sim.shadowEmbraceRem = 12
            sim.shadowEmbraceStacks = (sim.shadowEmbraceStacks < 3) and (sim.shadowEmbraceStacks + 1) or 3
        elseif spec == "DEMONOLOGY" and not isFromCurrentCast and hadDecimation and sim.targetHP <= 35 then
            sim.decimationRem = 10
        end

    elseif spell == RS.SOUL_FIRE then
        if spec == "DEMONOLOGY" then
            if not isFromCurrentCast and hadDecimation and sim.targetHP <= 35 then
                sim.decimationRem = 10
            end
            if sim.moltenCoreStacks > 0 then
                sim.moltenCoreStacks = sim.moltenCoreStacks - 1
                if sim.moltenCoreStacks == 0 then sim.moltenCoreRem = 0 end
            end
        end

    elseif spell == RS.INCINERATE then
        if spec == "DEMONOLOGY" then
            if not isFromCurrentCast and hadDecimation and sim.targetHP <= 35 then
                sim.decimationRem = 10
            end
            if sim.moltenCoreStacks > 0 then
                sim.moltenCoreStacks = sim.moltenCoreStacks - 1
                if sim.moltenCoreStacks == 0 then sim.moltenCoreRem = 0 end
            end
        elseif spec == "DESTRUCTION" and sim.backdraftStacks > 0 then
            sim.backdraftStacks = sim.backdraftStacks - 1
            if sim.backdraftStacks == 0 then sim.backdraftRem = 0 end
        end

    elseif spell == RS.CORRUPTION then
        sim.corruptionRem = 18

    elseif spell == RS.IMMOLATE then
        sim.immolateRem = 15

    elseif spell == RS.UNSTABLE_AFFLICTION then
        sim.uaRem = 15

    elseif spell == RS.HAUNT then
        sim.hauntRem = 12
        sim.hauntCD = 8
        if spec == "AFFLICTION" then
            if sim.corruptionRem > 0 then
                sim.corruptionRem = 18
            end
            sim.shadowEmbraceRem = 12
            sim.shadowEmbraceStacks = (sim.shadowEmbraceStacks < 3) and (sim.shadowEmbraceStacks + 1) or 3
        end

    elseif spell == RS.CURSE_DOOM then
        sim.myCurseRem = 60
        sim.realMyCurseRem = 60
        sim.doomCD = 60

    elseif spell == RS.CURSE_AGONY then
        sim.myCurseRem = 24
        sim.realMyCurseRem = 24

    elseif spell == RS.CURSE_ELEMENTS then
        sim.elementsRem = 300
        sim.myCurseRem = 300
        sim.realMyCurseRem = 300

    elseif spell == RS.DRAIN_SOUL then
        if spec == "AFFLICTION" and sim.corruptionRem > 0 then
            sim.corruptionRem = 18
        end

    elseif spell == RS.CONFLAGRATE then
        sim.conflagCD = 10
        sim.backdraftRem = 15
        sim.backdraftStacks = 3

    elseif spell == RS.CHAOS_BOLT then
        sim.chaosBoltCD = 12
        if sim.backdraftStacks > 0 then
            sim.backdraftStacks = sim.backdraftStacks - 1
            if sim.backdraftStacks == 0 then sim.backdraftRem = 0 end
        end
    end
end

function Rotation:BuildSimState(spec)
    local st = ns.state
    local S = ns.Spells
    local now = st.now

    local function myDebuffRem(spellMeta)
        local d = st.myDebuffs[spellMeta.name]
        return d and d.remaining or 0
    end

    local function myBuff(spellMeta)
        return st.playerBuffs[spellMeta.name]
    end

    -- Unified Shadow Mastery / +5% Spell Crit check from ANY Warlock (or Mage if enabled)
    local critEntry = ns.Trackers:GetSpellCritDebuff()
    local smRem = 0
    if critEntry then
        if critEntry.hasTimer then
            smRem = critEntry.remaining or 0
        else
            smRem = 30
        end
    end

    -- Any Warlock curse cast by the player on the target (Doom/Agony/Elements/Tongues/Weakness/Exhaustion)
    local myCurse = ns.Trackers:GetMyCurseDebuff()
    local myCurseRemVal = 0
    if myCurse then
        myCurseRemVal = myCurse.hasTimer and (myCurse.remaining or 0) or 60
    end

    -- Strictly Curse of the Elements (never Ebon Plague / Earth and Moon)
    local elemEntry = st.myDebuffs[S.CURSE_ELEMENTS.name] or st.anyDebuffs[S.CURSE_ELEMENTS.name]
    local elemRemVal = 0
    if elemEntry then
        elemRemVal = elemEntry.hasTimer and (elemEntry.remaining or 0) or 300
    end

    local ltBuff = ns.Trackers:GetLifeTapBuff()
    local decBuff = ns.Trackers:GetDecimationBuff()
    local mcBuff = myBuff(S.MOLTEN_CORE)
    local stBuff = myBuff(S.SHADOW_TRANCE)
    local bdBuff = myBuff(S.BACKDRAFT)
    local fdBuff = myBuff(S.FEL_DOMINATION)
    local seDebuff = st.myDebuffs[S.SHADOW_EMBRACE.name]

    local hauntCD, _, hauntDur = ns.Trackers:GetSpellCD(S.HAUNT.name)
    local conflagCD, _, conflagDur = ns.Trackers:GetSpellCD(S.CONFLAGRATE.name)
    local chaosBoltCD, _, chaosBoltDur = ns.Trackers:GetSpellCD(S.CHAOS_BOLT.name)
    local doomCD, _, doomDur = ns.Trackers:GetSpellCD(S.CURSE_DOOM.name)
    local deCD, _, deDur = ns.Trackers:GetSpellCD(S.DEMONIC_EMPOWERMENT.name)
    local fdCD, _, fdDur = ns.Trackers:GetSpellCD(S.FEL_DOMINATION.name)

    local actualDoomCD = (doomDur and doomDur > 1.6) and doomCD or 0
    if self.doomCastTime and self.doomCastTime > now and actualDoomCD < 1.0 then
        actualDoomCD = 60
    end

    local trackDE = (spec == "DEMONOLOGY")
        and self.hasDemonicEmpowerment
        and (ns.db.trackDemonicEmpowerment ~= false)
        and st.inCombat
        and st.hasLivingPet

    local sim = {
        timeOffset = 0,
        gcd = self:GetGCD(),
        inCombat = st.inCombat,
        targetHP = st.targetHP,
        targetTTD = st.targetTTD,
        isBoss = st.isBoss,
        isEncounterAdd = st.isEncounterAdd,
        needsShadowMastery = st.needsShadowMastery and self.hasISB,
        hasLivingPet = st.hasLivingPet,
        needsPet = st.needsPet,
        hasFelDomBuff = (fdBuff ~= nil),
        felDomCD = (fdDur and fdDur > 1.6) and fdCD or 0,
        canDemonicEmp = trackDE,
        demonicEmpCD = (deDur and deDur > 1.6) and deCD or 0,
        manaPct = st.manaPct,
        manaMax = st.manaMax,
        isChanneling = st.isChanneling,
        currentCastRemaining = st.castRemaining,
        lastWasHardCast = false,

        corruptionRem = myDebuffRem(S.CORRUPTION),
        immolateRem = myDebuffRem(S.IMMOLATE),
        uaRem = myDebuffRem(S.UNSTABLE_AFFLICTION),
        hauntRem = myDebuffRem(S.HAUNT),
        hauntCD = (hauntDur and hauntDur > 1.6) and hauntCD or 0,
        shadowEmbraceRem = seDebuff and seDebuff.remaining or 0,
        shadowEmbraceStacks = seDebuff and seDebuff.count or 0,
        shadowMasteryRem = smRem,
        myCurseRem = myCurseRemVal,
        realMyCurseRem = myCurseRemVal,
        doomCD = actualDoomCD,
        elementsRem = elemRemVal,

        lifeTapRem = ltBuff and ltBuff.remaining or 0,
        decimationRem = decBuff and decBuff.remaining or 0,
        moltenCoreRem = mcBuff and mcBuff.remaining or 0,
        moltenCoreStacks = mcBuff and mcBuff.count or 0,
        shadowTranceRem = stBuff and stBuff.remaining or 0,
        backdraftRem = bdBuff and bdBuff.remaining or 0,
        backdraftStacks = bdBuff and bdBuff.count or 0,

        conflagCD = (conflagDur and conflagDur > 1.6) and conflagCD or 0,
        chaosBoltCD = (chaosBoltDur and chaosBoltDur > 1.6) and chaosBoltCD or 0,

        immolateCast = self:GetCastTime(RS.IMMOLATE),
        uaCast = self:GetCastTime(RS.UNSTABLE_AFFLICTION),
        hauntCast = self:GetCastTime(RS.HAUNT),
        sbCast = self:GetCastTime(RS.SHADOW_BOLT),
    }

    local targetGUID = UnitGUID("target")
    local flight = targetGUID and self.inFlight[targetGUID]
    if flight then
        if flight.SHADOW_BOLT and flight.SHADOW_BOLT > now then
            if self.hasISB and sim.shadowMasteryRem < 25 then
                sim.shadowMasteryRem = 30
            end
            if spec == "AFFLICTION" and sim.corruptionRem > 0 then
                sim.corruptionRem = 18
            end
        else
            flight.SHADOW_BOLT = nil
        end
        if flight.HAUNT and flight.HAUNT > now then
            if sim.hauntRem < 10 then
                sim.hauntRem = 12
            end
            if spec == "AFFLICTION" and sim.corruptionRem > 0 then
                sim.corruptionRem = 18
            end
        else
            flight.HAUNT = nil
        end
        if not flight.SHADOW_BOLT and not flight.HAUNT then
            self.inFlight[targetGUID] = nil
        end
    end

    if st.castingSpell and not st.isChanneling and st.castRemaining > 0.05 then
        local activeSpell = nil
        for _, sp in pairs(RS) do
            if sp.name == st.castingSpell then
                activeSpell = sp
                break
            end
        end
        if activeSpell then
            self:ApplySpellOutcome(sim, activeSpell, spec, true)
        else
            self:AdvanceSim(sim, st.castRemaining)
            sim.lastWasHardCast = true
        end
    elseif not st.isChanneling and st.gcdRemaining > 0.05 then
        self:AdvanceSim(sim, st.gcdRemaining)
    end

    return sim
end

function Rotation:ResolvePrimaryFlash(suggestedFlash, spell)
    local st = ns.state
    if suggestedFlash == "NONE" then
        return nil
    end
    if not st.inCombat and not st.hasHostileTarget then
        return nil
    end

    if suggestedFlash == "URGENT" or suggestedFlash == "PROC" then
        return suggestedFlash
    end

    if st.isChanneling then
        if spell ~= RS.DRAIN_SOUL then
            return "READY"
        end
        return suggestedFlash
    end

    if st.castingSpell and st.castRemaining > 0.50 then
        return nil
    end

    if st.inCombat then
        return suggestedFlash or "READY"
    end

    return suggestedFlash
end

function Rotation:Update()
    if ns.testMode or not ns.UI or not ns.UI.frame or not ns.UI.frame:IsShown() then
        return
    end

    local st = ns.state
    local spec = ns.spec or "DEMONOLOGY"
    local aoeActive = self:IsAoEModeActive(st.now)

    -- Out of combat with no hostile target: keep priority queue clean
    -- (In combat without a hostile target, still surface urgent missing-pet summon!)
    if not st.hasHostileTarget and not (st.inCombat and st.needsPet) then
        for i = 1, 3 do
            ns.UI:SetPrioritySlot(i, nil)
            self.lastQueue[i] = nil
        end
        return
    end

    local engine = self.engines[spec]
    if not engine or not engine.PickNext then
        return
    end

    local sim = self:BuildSimState(spec)
    local aoeStandbyShown = false

    for slot = 1, 3 do
        if aoeStandbyShown then
            ns.UI:SetPrioritySlot(slot, nil)
            self.lastQueue[slot] = nil
        else
            local spell, flashHint, reason

            -- Top-priority override: Living Pet Check (overrides both AoE and single-target)
            if sim.needsPet then
                if sim.inCombat and self.hasFelDom and sim.felDomCD <= 0.1 and not sim.hasFelDomBuff then
                    spell, flashHint, reason = RS.FEL_DOMINATION, "URGENT", "missing_pet_fd"
                else
                    spell, flashHint, reason = self:GetSpecPetSpell(spec), "URGENT", "missing_pet"
                end
            elseif not st.hasHostileTarget then
                spell = nil
            elseif aoeActive then
                spell, flashHint, reason = self:PickAoENext(sim, spec)
                if reason == "aoe_standby" then
                    aoeStandbyShown = true
                end
            else
                spell, flashHint, reason = engine:PickNext(sim, slot)
            end

            if spell then
                local _, cdStart, cdDur = ns.Trackers:GetSpellCD(spell.name)
                local flashMode = nil
                if slot == 1 then
                    flashMode = self:ResolvePrimaryFlash(flashHint, spell)
                elseif slot == 2 and (flashHint == "URGENT" or flashHint == "PROC") then
                    flashMode = flashHint
                end
                ns.UI:SetPrioritySlot(slot, spell.icon, flashMode, cdStart, cdDur, spell.tag)
                self.lastQueue[slot] = { tag = spell.tag, name = spell.name, reason = reason or "rotation" }
                if not aoeStandbyShown then
                    self:ApplySpellOutcome(sim, spell, spec, false)
                end
            else
                ns.UI:SetPrioritySlot(slot, nil)
                self.lastQueue[slot] = nil
            end
        end
    end
end

function Rotation:HandlePlayerCastSignal(spellName)
    if not spellName or spellName == "" then return end
    local now = GetTime()

    local aoeMeta = AOE_TRIGGERS[spellName]
    if aoeMeta then
        self.aoeSpell = aoeMeta
        self.aoeModeUntil = now + AOE_GRACE_SECONDS
        return
    end

    if self.aoeModeUntil and self.aoeModeUntil > now and SINGLE_TARGET_BREAKERS[spellName] then
        -- Keep AoE Mode active when weaving Shadow Bolt to refresh Shadow Mastery on a boss
        if spellName == RS.SHADOW_BOLT.name and ns.state.isBoss and self.hasISB then
            local smCut = (ns.db and ns.db.shadowMasteryThreshold) or 10
            local critEntry = ns.Trackers and ns.Trackers:GetSpellCritDebuff()
            local smRem = 0
            if critEntry then
                smRem = critEntry.hasTimer and (critEntry.remaining or 0) or 30
            end
            if smRem < smCut then
                self.aoeModeUntil = now + AOE_GRACE_SECONDS
                return
            end
        end
        -- Any other single-target spell breaks out of AoE Mode immediately
        self.aoeModeUntil = 0
        self.aoeSpell = nil
    end
end

local rFrame = CreateFrame("Frame", "CLC_LOCK_RotationEvents")
rFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
rFrame:RegisterEvent("PLAYER_TALENT_UPDATE")
rFrame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
rFrame:RegisterEvent("SPELLS_CHANGED")
rFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
rFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
rFrame:RegisterEvent("UNIT_AURA")
rFrame:RegisterEvent("UNIT_SPELLCAST_START")
rFrame:RegisterEvent("UNIT_SPELLCAST_STOP")
rFrame:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
rFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
rFrame:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
rFrame:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")

rFrame:SetScript("OnEvent", function(_, event, unit, spellName)
    if event == "PLAYER_ENTERING_WORLD"
        or event == "PLAYER_TALENT_UPDATE"
        or event == "ACTIVE_TALENT_GROUP_CHANGED"
        or event == "SPELLS_CHANGED" then
        Rotation:CheckTalents()

    elseif event == "PLAYER_REGEN_ENABLED" then
        Rotation.aoeModeUntil = 0
        Rotation.aoeSpell = nil
        ns.state.aoeMode = false
        ns.state.aoeSpell = nil
        for g in pairs(Rotation.inFlight) do
            Rotation.inFlight[g] = nil
        end

    elseif event == "PLAYER_TARGET_CHANGED" then
        if not ns.testMode and ns.Trackers then
            ns.Trackers:RefreshState()
            Rotation:Update()
        end

    elseif unit == "player" then
        if event == "UNIT_AURA" then
            if not ns.testMode and ns.Trackers then
                ns.Trackers:Update()
                Rotation:Update()
            end
            return
        end

        if event == "UNIT_SPELLCAST_START" then
            local activeName = (spellName and spellName ~= "") and spellName or UnitCastingInfo("player")
            Rotation:HandlePlayerCastSignal(activeName)

        elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
            local activeName = (spellName and spellName ~= "") and spellName or UnitChannelInfo("player")
            Rotation:HandlePlayerCastSignal(activeName)

        elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
            -- Refresh grace window as Hellfire / Rain of Fire channel finishes
            if Rotation.aoeSpell and Rotation.aoeModeUntil > 0 then
                Rotation.aoeModeUntil = GetTime() + AOE_GRACE_SECONDS
            end

        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            local now = GetTime()
            Rotation:HandlePlayerCastSignal(spellName)
            if spellName == RS.SHADOW_BOLT.name or spellName == RS.HAUNT.name then
                for g, f in pairs(Rotation.inFlight) do
                    if (not f.SHADOW_BOLT or f.SHADOW_BOLT <= now) and (not f.HAUNT or f.HAUNT <= now) then
                        Rotation.inFlight[g] = nil
                    end
                end
                local targetGUID = UnitGUID("target")
                if targetGUID then
                    local flight = Rotation.inFlight[targetGUID]
                    if not flight then
                        flight = {}
                        Rotation.inFlight[targetGUID] = flight
                    end
                    if spellName == RS.SHADOW_BOLT.name then
                        flight.SHADOW_BOLT = now + 1.3
                    else
                        flight.HAUNT = now + 1.4
                    end
                end
            elseif spellName == RS.CURSE_DOOM.name then
                Rotation.doomCastTime = now + 1.0
            end
        end

        if not ns.testMode and ns.Trackers then
            ns.Trackers:RefreshState()
            Rotation:Update()
        end
    end
end)
