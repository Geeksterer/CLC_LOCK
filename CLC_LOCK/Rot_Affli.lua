local addonName, ns = ...
if not ns.isWarlock then return end

local Rot = ns.Rotation
local RS = Rot.Spells

local Affli = {}
Rot.engines.AFFLICTION = Affli

function Affli:PickNext(sim)
    local smCut = ns.db.shadowMasteryThreshold or 10
    local ltCut = ns.db.lifeTapRefresh or 5
    local manaCut = ns.db.manaThreshold or 25
    local hauntCut = ns.db.affliHauntRefresh or 3
    local corrDanger = ns.db.affliCorruptionDanger or 4

    local curseSpell, cursePref = Rot:GetPreferredCurseSpell("AFFLICTION")
    local curseRem = (cursePref == "ELEMENTS") and sim.elementsRem or sim.myCurseRem

    if sim.manaPct <= 10 then
        return RS.LIFE_TAP_MANA, "URGENT", "mana<=10%"
    end

    if sim.corruptionRem <= 0.1 then
        if sim.needsShadowMastery and sim.shadowMasteryRem <= 0.1 and not sim.lastWasHardCast then
            return RS.SHADOW_BOLT, "URGENT", "opener_sm"
        end
        return RS.CORRUPTION, "URGENT", "corr_missing"
    elseif sim.corruptionRem <= corrDanger then
        if sim.hauntCD <= 0.1 then
            return RS.HAUNT, "URGENT", "corr_rescue"
        elseif sim.targetHP <= 25 then
            return RS.DRAIN_SOUL, "URGENT", "corr_rescue"
        else
            return RS.SHADOW_BOLT, "URGENT", "corr_rescue"
        end
    end

    if sim.hauntCD <= 0.1 and sim.hauntRem <= hauntCut then
        return RS.HAUNT, "URGENT", "haunt<=" .. hauntCut .. "s"
    end

    if sim.needsShadowMastery and sim.shadowMasteryRem < smCut then
        local flash = (sim.shadowMasteryRem <= 4.0) and "URGENT" or "READY"
        return RS.SHADOW_BOLT, flash, "shadow_mastery"
    end

    if sim.lastWasHardCast then
        if sim.shadowTranceRem > 0 and sim.targetHP > 25 then
            return RS.SHADOW_BOLT, "PROC", "nightfall"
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

    local uaLead = (sim.uaCast > 0) and sim.uaCast or 1.3
    if sim.uaRem <= uaLead then
        return RS.UNSTABLE_AFFLICTION, "READY", "ua"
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

    if sim.shadowTranceRem > 0 and sim.targetHP > 25 then
        return RS.SHADOW_BOLT, "PROC", "nightfall"
    end

    if sim.targetHP <= 25 then
        return RS.DRAIN_SOUL, "PROC", "execute_ds"
    end

    return RS.SHADOW_BOLT, nil, "filler"
end
