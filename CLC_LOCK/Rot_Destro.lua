local addonName, ns = ...
if not ns.isWarlock then return end

local Rot = ns.Rotation
local RS = Rot.Spells

local Destro = {}
Rot.engines.DESTRUCTION = Destro

function Destro:PickNext(sim)
    local smCut = ns.db.shadowMasteryThreshold or 10
    local ltCut = ns.db.lifeTapRefresh or 5
    local manaCut = ns.db.manaThreshold or 25

    local curseSpell, cursePref = Rot:GetPreferredCurseSpell("DESTRUCTION")
    local curseRem = (cursePref == "ELEMENTS") and sim.elementsRem or sim.myCurseRem

    if sim.manaPct <= 10 then
        return RS.LIFE_TAP_MANA, "URGENT", "mana<=10%"
    end

    if sim.needsShadowMastery and sim.shadowMasteryRem < smCut then
        local flash = (sim.shadowMasteryRem <= 4.0) and "URGENT" or "READY"
        return RS.SHADOW_BOLT, flash, "shadow_mastery"
    end

    if sim.lastWasHardCast then
        if sim.conflagCD <= 0.1 and sim.immolateRem > 0.5 then
            return RS.CONFLAGRATE, "READY", "weave_conflag"
        end
        if sim.lifeTapRem <= ltCut then
            return RS.LIFE_TAP, "READY", "lt_buff<=" .. ltCut .. "s"
        end
        if sim.manaPct <= manaCut then
            return RS.LIFE_TAP_MANA, "READY", "weave_mana<=" .. manaCut .. "%"
        end
        if curseRem <= 0.1 then
            return curseSpell, "READY", "weave_curse"
        end
    end

    local immoLead = (sim.immolateCast > 0) and sim.immolateCast or 1.3
    if sim.immolateRem <= immoLead then
        return RS.IMMOLATE, "READY", "immolate"
    end

    if sim.conflagCD <= 0.1 and sim.immolateRem > 0.5 then
        return RS.CONFLAGRATE, "READY", "conflag"
    end

    if sim.chaosBoltCD <= 0.1 then
        return RS.CHAOS_BOLT, "READY", "chaos_bolt"
    end

    if curseRem <= 0.1 then
        return curseSpell, "READY", "curse"
    end

    if sim.manaPct <= manaCut then
        return RS.LIFE_TAP_MANA, "READY", "mana<=" .. manaCut .. "%"
    end
    if sim.inCombat and sim.lifeTapRem <= 0.1 then
        return RS.LIFE_TAP, "READY", "lt_buff_missing"
    end

    local flash = (sim.backdraftStacks > 0) and "PROC" or nil
    return RS.INCINERATE, flash, "filler"
end
