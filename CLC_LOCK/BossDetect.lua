local addonName, ns = ...
if not ns.isWarlock then return end

local BossDetect = {}
ns.BossDetect = BossDetect

local tonumber = tonumber
local bit_band = bit.band

BossDetect.inBossEncounter = false
BossDetect.currentBossName = nil

-- WotLK 3.3.5a Raid Boss NPC IDs (ICC, RS, ToC, Ulduar, Naxx, OS, EoE, Onyxia, VoA)
-- Plus Heroic Training Dummy (31146) for town testing
BossDetect.BOSS_IDS = {
    -- Icecrown Citadel
    [36612] = true, -- Lord Marrowgar
    [36855] = true, -- Lady Deathwhisper
    [37813] = true, -- Deathbringer Saurfang
    [36626] = true, -- Festergut
    [36627] = true, -- Rotface
    [36678] = true, -- Professor Putricide
    [37970] = true, -- Prince Valanar
    [37972] = true, -- Prince Keleseth
    [37973] = true, -- Prince Taldaram
    [37955] = true, -- Blood-Queen Lana'thel
    [36789] = true, -- Valithria Dreamwalker
    [36853] = true, -- Sindragosa
    [36597] = true, -- The Lich King

    -- Ruby Sanctum
    [39751] = true, -- Baltharus the Warborn
    [39747] = true, -- Saviana Ragefire
    [39746] = true, -- General Zarithrian
    [39863] = true, -- Halion (Physical)
    [40142] = true, -- Halion (Twilight)

    -- Trial of the Crusader / Grand Crusader
    [34796] = true, -- Gormok the Impaler
    [35144] = true, -- Acidmaw
    [34799] = true, -- Dreadscale
    [34797] = true, -- Icehowl
    [34780] = true, -- Lord Jaraxxus
    [34497] = true, -- Fjola Lightbane
    [34496] = true, -- Eydis Darkbane
    [34564] = true, -- Anub'arak

    -- Ulduar
    [33113] = true, -- Flame Leviathan
    [33118] = true, -- Ignis the Furnace Master
    [33186] = true, -- Razorscale
    [33293] = true, -- XT-002 Deconstructor
    [32867] = true, -- Steelbreaker
    [32927] = true, -- Runemaster Molgeim
    [32857] = true, -- Stormcaller Brundir
    [32930] = true, -- Kologarn
    [33515] = true, -- Auriaya
    [32845] = true, -- Hodir
    [32865] = true, -- Thorim
    [32906] = true, -- Freya
    [33350] = true, -- Mimiron
    [33432] = true, -- Leviathan Mk II
    [33651] = true, -- VX-001
    [33670] = true, -- Aerial Command Unit
    [33271] = true, -- General Vezax
    [33288] = true, -- Yogg-Saron
    [32871] = true, -- Algalon the Observer

    -- Naxxramas
    [15956] = true, -- Anub'Rekhan
    [15953] = true, -- Grand Widow Faerlina
    [15952] = true, -- Maexxna
    [15954] = true, -- Noth the Plaguebringer
    [15936] = true, -- Heigan the Unclean
    [16011] = true, -- Loatheb
    [16061] = true, -- Instructor Razuvious
    [16060] = true, -- Gothik the Harvester
    [16063] = true, -- Sir Zeliek
    [16064] = true, -- Thane Korth'azz
    [16065] = true, -- Lady Blaumeux
    [30549] = true, -- Baron Rivendare
    [16028] = true, -- Patchwerk
    [15931] = true, -- Grobbulus
    [15932] = true, -- Gluth
    [15928] = true, -- Thaddius
    [15989] = true, -- Sapphiron
    [15990] = true, -- Kel'Thuzad

    -- Single-Boss Raids & Vault of Archavon
    [28860] = true, -- Sartharion
    [28859] = true, -- Malygos
    [10184] = true, -- Onyxia
    [31125] = true, -- Archavon the Stone Watcher
    [33993] = true, -- Emalon the Storm Watcher
    [35013] = true, -- Koralon the Flame Watcher
    [38433] = true, -- Toravon the Ice Watcher

    -- Testing (Boss-Level Training Dummies)
    [31146] = true, -- Heroic Training Dummy
}

-- Priority Encounter Adds (handles add-driven fights like Valithria or early add swaps)
BossDetect.ENCOUNTER_ADD_IDS = {
    -- ICC Encounter Adds
    [36619] = true, -- Bone Spike (Marrowgar)
    [38711] = true, -- Bone Spike (Marrowgar alt)
    [38712] = true, -- Bone Spike (Marrowgar alt)
    [37890] = true, -- Cult Fanatic (LDW)
    [37949] = true, -- Cult Adherent (LDW)
    [38136] = true, -- Reanimated Fanatic (LDW)
    [38010] = true, -- Reanimated Adherent (LDW)
    [38508] = true, -- Blood Beast (Saurfang)
    [37697] = true, -- Volatile Ooze (Putricide)
    [37562] = true, -- Gas Cloud (Putricide)
    [38454] = true, -- Kinetic Bomb (Blood Princes)
    [36791] = true, -- Blazing Skeleton (Valithria)
    [37868] = true, -- Risen Archmage (Valithria)
    [37886] = true, -- Gluttonous Abomination (Valithria)
    [37934] = true, -- Blistering Zombie (Valithria)
    [37863] = true, -- Suppresser (Valithria)
    [36980] = true, -- Ice Tomb (Sindragosa)
    [37695] = true, -- Shambling Horror (Lich King)
    [37698] = true, -- Drudge Ghoul (Lich King)
    [36609] = true, -- Val'kyr Shadowguard (Lich King)
    [36701] = true, -- Raging Spirit (Lich King)
    [39190] = true, -- Wicked Spirit (Lich King)

    -- Ruby Sanctum Adds
    [40681] = true, -- Living Inferno (Halion)
    [40683] = true, -- Living Ember (Halion)
    [39814] = true, -- Onyx Flamecaller (Zarithrian)

    -- ToC Adds
    [34826] = true, -- Mistress of Pain (Jaraxxus)
    [34815] = true, -- Felflame Infernal (Jaraxxus)
    [34825] = true, -- Nether Portal (Jaraxxus)
    [34813] = true, -- Infernal Volcano (Jaraxxus)
    [34607] = true, -- Nerubian Burrower (Anub'arak)
}

-- Extract 3.3.5a NPC entry ID from a 64-bit hex GUID (0xF130008EF5000001)
function BossDetect:GetNPCIDFromGUID(guid)
    if not guid or #guid < 12 then return nil end
    local unitType = bit_band(tonumber(guid:sub(3, 5), 16) or 0, 0x00F)
    -- 3 = Creature/NPC, 5 = Vehicle
    if unitType ~= 3 and unitType ~= 5 then
        return nil
    end
    return tonumber(guid:sub(7, 12), 16)
end

function BossDetect:GetUnitNPCID(unit)
    if not unit or not UnitExists(unit) then return nil end
    return self:GetNPCIDFromGUID(UnitGUID(unit))
end

function BossDetect:IsBossUnit(unit)
    if not unit or not UnitExists(unit) then return false end
    if UnitIsPlayer(unit) then return false end

    local npcID = self:GetUnitNPCID(unit)
    if npcID and self.BOSS_IDS[npcID] then
        return true
    end

    local level = UnitLevel(unit)
    local classif = UnitClassification(unit)
    if level == -1 or classif == "worldboss" then
        return true
    end

    return false
end

function BossDetect:IsEncounterAddUnit(unit)
    if not unit or not UnitExists(unit) then return false end
    if UnitIsPlayer(unit) then return false end
    if self:IsBossUnit(unit) then return false end

    local npcID = self:GetUnitNPCID(unit)
    if npcID and self.ENCOUNTER_ADD_IDS[npcID] then
        return true
    end

    -- Any hostile mob fought while a boss encounter is active counts as an encounter add
    if self.inBossEncounter and UnitCanAttack("player", unit) and not UnitIsDead(unit) then
        return true
    end

    return false
end

-- Check active boss1..boss4 frames + target/focus to flag boss encounters
function BossDetect:ScanEncounterState()
    if not InCombatLockdown() then
        self.inBossEncounter = false
        self.currentBossName = nil
        return false
    end

    for i = 1, 4 do
        local u = "boss" .. i
        if UnitExists(u) and not UnitIsDead(u) then
            self.inBossEncounter = true
            self.currentBossName = UnitName(u)
            return true
        end
    end

    if UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target") then
        if self:IsBossUnit("target") then
            self.inBossEncounter = true
            self.currentBossName = UnitName("target")
            return true
        end
        local tid = self:GetUnitNPCID("target")
        if tid and self.ENCOUNTER_ADD_IDS[tid] then
            self.inBossEncounter = true
            return true
        end
    end

    if UnitExists("focus") and UnitCanAttack("player", "focus") and not UnitIsDead("focus") then
        if self:IsBossUnit("focus") then
            self.inBossEncounter = true
            self.currentBossName = UnitName("focus")
            return true
        end
    end

    return self.inBossEncounter
end

-- Main query used by Trackers & Rotation Engines:
-- Returns true for Bosses and Boss-Encounter Adds; returns false for regular trash
function BossDetect:NeedsShadowMastery(unit)
    unit = unit or "target"
    if not UnitExists(unit) or UnitIsDead(unit) or not UnitCanAttack("player", unit) then
        return false
    end

    if self:IsBossUnit(unit) then
        return true
    end

    if self:IsEncounterAddUnit(unit) then
        return true
    end

    return false
end

-- Event listener for encounter engagement, combat log boss detection, and combat reset
local frame = CreateFrame("Frame", "CLC_LOCK_BossDetectFrame")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
frame:RegisterEvent("PLAYER_TARGET_CHANGED")
frame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")

frame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_REGEN_ENABLED" then
        BossDetect.inBossEncounter = false
        BossDetect.currentBossName = nil
    elseif event == "PLAYER_REGEN_DISABLED" or event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" or event == "PLAYER_TARGET_CHANGED" then
        BossDetect:ScanEncounterState()
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        if BossDetect.inBossEncounter or not InCombatLockdown() then return end
        local _, _, srcGUID, srcName, _, dstGUID, dstName = ...
        local srcID = BossDetect:GetNPCIDFromGUID(srcGUID)
        if srcID and (BossDetect.BOSS_IDS[srcID] or BossDetect.ENCOUNTER_ADD_IDS[srcID]) then
            BossDetect.inBossEncounter = true
            BossDetect.currentBossName = srcName
            return
        end
        local dstID = BossDetect:GetNPCIDFromGUID(dstGUID)
        if dstID and (BossDetect.BOSS_IDS[dstID] or BossDetect.ENCOUNTER_ADD_IDS[dstID]) then
            BossDetect.inBossEncounter = true
            BossDetect.currentBossName = dstName
        end
    end
end)
