local addonName, ns = ...
if not ns.isWarlock then return end

local Rot = ns.Rotation
local RS = Rot.Spells

local Demo = {}
Rot.engines.DEMONOLOGY = Demo

function Demo:PickNext(sim)
    local smCut = ns.db.shadowMasteryThreshold or 10
    local ltCut = ns.db.lifeTapRefresh or 5
    local manaCut = ns.db.manaThreshold or 25
    local burnCut = ns.db.demoBurnCutoff or 20

    local curseSpell, cursePref = Rot:GetPreferredCurseSpell("DEMONOLOGY")
    local curseRem = (cursePref == "ELEMENTS") and sim.elementsRem or sim.myCurseRem

    -- 1. Emergency Mana
    if sim.manaPct <= 10 then
        return RS.LIFE_TAP_MANA, "URGENT", "mana<=10%"
    end

    -- 2. Shadow Mastery (<10s on Bosses & Encounter Adds only; never trash)
    if sim.needsShadowMastery and sim.shadowMasteryRem < smCut then
        local flash = (sim.shadowMasteryRem <= 4.0) and "URGENT" or "READY"
        return RS.SHADOW_BOLT, flash, "shadow_mastery"
    end

    -- PHASE 3: UNDER 20% HP BURN (Suppress Immolate & Corruption completely)
    if sim.targetHP < burnCut then
        if cursePref == "ELEMENTS" and curseRem <= 0.1 then
            return RS.CURSE_ELEMENTS, "READY", "coe_burn"
        end
        if sim.manaPct <= manaCut and sim.lastWasHardCast then
            return RS.LIFE_TAP_MANA, "READY", "burn_mana<=" .. manaCut .. "%"
        end
        if sim.decimationRem <= 0.1 then
            if sim.moltenCoreStacks > 0 and sim.moltenCoreRem > 0 then
                return RS.INCINERATE, "PROC", "proc_decim"
            end
            return RS.SHADOW_BOLT, "READY", "proc_decim"
        end
        return RS.SOUL_FIRE, "PROC", "burn_sf"
    end

    -- PHASES 1 & 2: ABOVE 20% HP
    if sim.lastWasHardCast then
        if sim.lifeTapRem <= ltCut then
            return RS.LIFE_TAP, "READY", "lt_buff<=" .. ltCut .. "s"
        end
        if sim.manaPct <= manaCut then
            return RS.LIFE_TAP_MANA, "READY", "weave_mana<=" .. manaCut .. "%"
        end
        if curseRem <= 0.1 then
            return curseSpell, "READY", "weave_curse"
        end
        if sim.corruptionRem <= 0.1 then
            return RS.CORRUPTION, "READY", "weave_corr"
        end
    end

    if sim.manaPct <= manaCut then
        return RS.LIFE_TAP_MANA, "READY", "mana<=" .. manaCut .. "%"
    end
    if sim.inCombat and sim.lifeTapRem <= 0.1 then
        return RS.LIFE_TAP, "READY", "lt_buff_missing"
    end

    local immoLead = (sim.immolateCast > 0) and sim.immolateCast or 1.4
    if sim.immolateRem <= immoLead then
        return RS.IMMOLATE, "READY", "immolate"
    end

    if curseRem <= 0.1 then
        return curseSpell, "READY", "curse"
    end

    if sim.corruptionRem <= 0.1 then
        return RS.CORRUPTION, "READY", "corruption"
    end

    if sim.decimationRem > 0.1 then
        return RS.SOUL_FIRE, "PROC", "decimation"
    end

    if sim.moltenCoreStacks > 0 and sim.moltenCoreRem > 0 then
        return RS.INCINERATE, "PROC", "molten_core"
    end

    return RS.SHADOW_BOLT, nil, "filler"
end
