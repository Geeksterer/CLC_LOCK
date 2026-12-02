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
local max = math.max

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
}
Rotation.Spells = RS

local ISB_TALENT_NAME = GetSpellInfo(17793) or "Improved Shadow Bolt"
Rotation.hasISB = true

Rotation.inFlight = {}
Rotation.inFlightTargetGUID = nil
Rotation.doomCastTime = 0

function Rotation:CheckTalents()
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
    local sbCast = self:GetCastTime(RS.SHADOW_BOLT)
    if sbCast and sbCast > 0 then
        local est = 1.5 * (sbCast / 2.5)
        if est < 1.0 then est = 1.0 end
        if est > 1.5 then est = 1.5 end
        return est
    end
    return 1.35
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

-- Curse of Doom eligibility: Bosses only (never adds/trash), strictly >35% HP, and off CD
function Rotation:CanCastCurseOfDoom(sim)
    return sim.isBoss and (sim.targetHP > 35) and (sim.doomCD <= 0.1)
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

    if sim.moltenCoreRem <= 0 then sim.moltenCoreStacks = 0 end
    if sim.backdraftRem <= 0 then sim.backdraftStacks = 0 end
    if sim.shadowEmbraceRem <= 0 then sim.shadowEmbraceStacks = 0 end
end

function Rotation:ApplySpellOutcome(sim, spell, spec, isFromCurrentCast)
    if not spell then return end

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
        else
            castTime = self:GetCastTime(spell)
            if spell == RS.SOUL_FIRE and sim.decimationRem > 0 and not ns.state.playerBuffs[ns.Spells.DECIMATION.name] then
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

    if spell == RS.SHADOW_BOLT then
        if self.hasISB then
            sim.shadowMasteryRem = 30
        end
        if spec == "AFFLICTION" then
            if sim.corruptionRem > 0 then
                sim.corruptionRem = 18
            end
            sim.shadowEmbraceRem = 12
            sim.shadowEmbraceStacks = (sim.shadowEmbraceStacks < 3) and (sim.shadowEmbraceStacks + 1) or 3
        elseif spec == "DEMONOLOGY" and sim.targetHP <= 35 then
            sim.decimationRem = 10
        end

    elseif spell == RS.SOUL_FIRE then
        if spec == "DEMONOLOGY" then
            if sim.targetHP <= 35 then
                sim.decimationRem = 10
            end
            if sim.moltenCoreStacks > 0 then
                sim.moltenCoreStacks = sim.moltenCoreStacks - 1
                if sim.moltenCoreStacks == 0 then sim.moltenCoreRem = 0 end
            end
        end

    elseif spell == RS.INCINERATE then
        if spec == "DEMONOLOGY" then
            if sim.targetHP <= 35 then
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
    -- If present on the boss without an exposed client timer (hasTimer == false), treat as covered (30s)
    -- so Shadow Bolt is only ever used as normal filler, never impatiently.
    local critEntry = ns.Trackers:GetSpellCritDebuff()
    local smRem = 0
    if critEntry then
        if critEntry.hasTimer then
            smRem = critEntry.remaining or 0
        else
            smRem = 30
        end
    end

    local myCurse = st.myDebuffs[S.CURSE_DOOM.name] or st.myDebuffs[S.CURSE_AGONY.name]
    local myCurseRemVal = myCurse and myCurse.remaining or 0
    local elemEntry = st.anyDebuffs[S.CURSE_ELEMENTS.name]
        or st.anyDebuffs[S.EARTH_AND_MOON.name]
        or st.anyDebuffs[S.EBON_PLAGUE.name]
    local elemRemVal = 0
    if elemEntry then
        elemRemVal = elemEntry.hasTimer and (elemEntry.remaining or 0) or 300
    end

    -- Unified Life Tap Glyph buff lookup (63321 first, then name)
    local ltBuff = ns.Trackers:GetLifeTapBuff()
    local decBuff = myBuff(S.DECIMATION)
    local mcBuff = myBuff(S.MOLTEN_CORE)
    local stBuff = myBuff(S.SHADOW_TRANCE)
    local bdBuff = myBuff(S.BACKDRAFT)
    local seDebuff = st.myDebuffs[S.SHADOW_EMBRACE.name]

    local hauntCD, _, hauntDur = ns.Trackers:GetSpellCD(S.HAUNT.name)
    local conflagCD, _, conflagDur = ns.Trackers:GetSpellCD(S.CONFLAGRATE.name)
    local chaosBoltCD, _, chaosBoltDur = ns.Trackers:GetSpellCD(S.CHAOS_BOLT.name)
    local doomCD, _, doomDur = ns.Trackers:GetSpellCD(S.CURSE_DOOM.name)

    local actualDoomCD = (doomDur and doomDur > 1.6) and doomCD or 0
    if self.doomCastTime and self.doomCastTime > now and actualDoomCD < 1.0 then
        actualDoomCD = 60
    end

    local sim = {
        timeOffset = 0,
        gcd = self:GetGCD(),
        inCombat = st.inCombat,
        targetHP = st.targetHP,
        isBoss = st.isBoss,
        isEncounterAdd = st.isEncounterAdd,
        needsShadowMastery = st.needsShadowMastery and self.hasISB,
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
    if targetGUID and targetGUID == self.inFlightTargetGUID then
        if self.inFlight.SHADOW_BOLT and self.inFlight.SHADOW_BOLT > now then
            if self.hasISB and sim.shadowMasteryRem < 25 then
                sim.shadowMasteryRem = 30
            end
            if spec == "AFFLICTION" and sim.corruptionRem > 0 then
                sim.corruptionRem = 18
            elseif spec == "DEMONOLOGY" and sim.targetHP <= 35 and sim.decimationRem < 8 then
                sim.decimationRem = 10
            end
        end
        if self.inFlight.HAUNT and self.inFlight.HAUNT > now then
            if sim.hauntRem < 10 then
                sim.hauntRem = 12
            end
            if spec == "AFFLICTION" and sim.corruptionRem > 0 then
                sim.corruptionRem = 18
            end
        end
        if self.inFlight.SOUL_FIRE and self.inFlight.SOUL_FIRE > now then
            if spec == "DEMONOLOGY" and sim.targetHP <= 35 and sim.decimationRem < 8 then
                sim.decimationRem = 10
            end
        end
        if self.inFlight.INCINERATE and self.inFlight.INCINERATE > now then
            if spec == "DEMONOLOGY" and sim.targetHP <= 35 and sim.decimationRem < 8 then
                sim.decimationRem = 10
            end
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
    if not st.hasHostileTarget then
        for i = 1, 3 do
            ns.UI:SetPrioritySlot(i, nil)
            self.lastQueue[i] = nil
        end
        return
    end

    local spec = ns.spec or "DEMONOLOGY"
    local engine = self.engines[spec]
    if not engine or not engine.PickNext then
        return
    end

    local sim = self:BuildSimState(spec)
    local _, cursePref = self:GetPreferredCurseSpell(spec)

    for slot = 1, 3 do
        -- Enforce Curse of Doom rules on every lookahead step:
        -- Never on adds/trash, only on bosses strictly >35% HP, and never while on CD
        if cursePref == "DOOM" then
            if self:CanCastCurseOfDoom(sim) then
                sim.myCurseRem = sim.realMyCurseRem
            else
                sim.myCurseRem = 999
            end
        end

        local spell, flashHint, reason = engine:PickNext(sim, slot)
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
            self:ApplySpellOutcome(sim, spell, spec, false)
        else
            ns.UI:SetPrioritySlot(slot, nil)
            self.lastQueue[slot] = nil
        end
    end
end

local rFrame = CreateFrame("Frame", "CLC_LOCK_RotationEvents")
rFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
rFrame:RegisterEvent("PLAYER_TALENT_UPDATE")
rFrame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
rFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
rFrame:RegisterEvent("UNIT_SPELLCAST_START")
rFrame:RegisterEvent("UNIT_SPELLCAST_STOP")
rFrame:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
rFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")

rFrame:SetScript("OnEvent", function(_, event, unit, spellName)
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
        Rotation:CheckTalents()

    elseif event == "PLAYER_TARGET_CHANGED" then
        Rotation.inFlight.SHADOW_BOLT = nil
        Rotation.inFlight.HAUNT = nil
        Rotation.inFlight.SOUL_FIRE = nil
        Rotation.inFlight.INCINERATE = nil
        Rotation.inFlightTargetGUID = UnitGUID("target")
        if not ns.testMode and ns.Trackers then
            ns.Trackers:RefreshState()
            Rotation:Update()
        end

    elseif unit == "player" then
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            local now = GetTime()
            Rotation.inFlightTargetGUID = UnitGUID("target")
            if spellName == RS.SHADOW_BOLT.name then
                Rotation.inFlight.SHADOW_BOLT = now + 1.3
            elseif spellName == RS.HAUNT.name then
                Rotation.inFlight.HAUNT = now + 1.4
            elseif spellName == RS.SOUL_FIRE.name then
                Rotation.inFlight.SOUL_FIRE = now + 1.3
            elseif spellName == RS.INCINERATE.name then
                Rotation.inFlight.INCINERATE = now + 1.2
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
