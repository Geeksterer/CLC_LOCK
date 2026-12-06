local addonName, ns = ...
CLC_LOCK = ns

local _, playerClass = UnitClass("player")
ns.isWarlock = (playerClass == "WARLOCK")
ns.addonName = addonName
ns.longName = "CLC Warlock"
ns.version = GetAddOnMetadata(addonName, "Version") or ""
ns.spec = "DEMONOLOGY"
ns.specSource = "INIT"
ns.inCombat = false
ns.testMode = false

-- 3.3.5a safe icon helper using GetSpellInfo (avoids GetSpellTexture spellID quirks)
function ns:GetSpellIcon(spellID)
    if not spellID then
        return "Interface\\Icons\\INV_Misc_QuestionMark"
    end
    local _, _, icon = GetSpellInfo(spellID)
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- In 3.3.5a, GetSpellInfo(spellName) returns non-nil only if the spell is in the player's spellbook
local function PlayerKnowsSpell(spellID)
    local name = GetSpellInfo(spellID)
    if not name or name == "" then
        return false
    end
    return (GetSpellInfo(name) ~= nil)
end

-- Default SavedVariables schema
ns.defaults = {
    locked = false,
    scale = 1.0,
    visibility = "ALWAYS", -- "ALWAYS", "COMBAT", "TARGET"
    showTargetCastBar = true, -- Auto-hiding top target cast bar + target-of-target pill
    showTTD = true, -- Docked Time-To-Die badge below Execute box (only shown when certain)
    position = {
        point = "CENTER",
        relPoint = "CENTER",
        x = 0,
        y = -160,
    },
    minimap = {
        hide = false,
        angle = 225,
    },
    manaThreshold = 25, -- % mana tick mark for Life Tap
    lifeTapRefresh = 5, -- seconds remaining on Glyph of Life Tap buff
    shadowMasteryThreshold = 10, -- seconds remaining on Shadow Mastery (boss/encounter add)
    respectMageCrit = true, -- skip Shadow Mastery if Improved Scorch / Winter's Chill is present
    demoBurnCutoff = 20, -- % target HP where Demo stops casting Immolate & Corruption
    trackDemonicEmpowerment = true, -- Track & suggest Demonic Empowerment (when spec'd)
    affliHauntRefresh = 3, -- seconds remaining on Haunt before refresh
    affliCorruptionDanger = 4, -- seconds remaining before Corruption failsafe triggers
    potionChoice = "WILD_MAGIC", -- "WILD_MAGIC" or "SPEED"
    preferredCurse = {
        DEMONOLOGY = "DOOM",
        AFFLICTION = "AGONY",
        DESTRUCTION = "DOOM",
    },
    -- 12 configurable tracker slots per spec (Slots 1-6 Left / Slots 7-12 Right)
    trackers = {
        DEMONOLOGY = {
            "CORRUPTION", "IMMOLATE", "CURSE", "SHADOW_MASTERY", "NONE", "NONE",
            "LIFE_TAP", "DECIMATION", "MOLTEN_CORE", "METAMORPHOSIS", "ENG_GLOVES", "POTION",
        },
        AFFLICTION = {
            "HAUNT", "UNSTABLE_AFFLICTION", "CORRUPTION", "CURSE", "SHADOW_EMBRACE", "SHADOW_MASTERY",
            "LIFE_TAP", "ERADICATION", "SHADOW_TRANCE", "TRINKET_1", "ENG_GLOVES", "POTION",
        },
        DESTRUCTION = {
            "IMMOLATE", "CURSE", "CORRUPTION", "SHADOW_MASTERY", "NONE", "NONE",
            "LIFE_TAP", "BACKDRAFT", "CONFLAGRATE", "CHAOS_BOLT", "ENG_GLOVES", "POTION",
        },
    },
}

local function MergeDefaults(target, defaults)
    if type(target) ~= "table" then
        target = {}
    end
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            target[k] = MergeDefaults(target[k], v)
        elseif target[k] == nil then
            target[k] = v
        end
    end
    return target
end

-- Always output to General chat tab (ChatFrame1) with fallback to DEFAULT_CHAT_FRAME
function ns:Print(msg)
    local chat = ChatFrame1 or DEFAULT_CHAT_FRAME
    if chat and chat.AddMessage then
        chat:AddMessage("|cff9482c9[CLC Warlock]|r " .. tostring(msg))
    end
end

function ns:AnnounceLoaded()
    local specName = ns.spec or "WARLOCK"
    ns:Print("v" .. ns.version .. " loaded (Spec: |cffffffff" .. specName .. "|r).")
    ns:Print("  |cffffff00Minimap Button:|r Left-click opens Config | Right-click locks/unlocks HUD | Drag to move.")
    ns:Print("  |cffffff00Commands (/clclock or /clcl):|r |cffffffffconfig|r (GUI), |cfffffffftest|r (preview), |cfffffffflock|r/|cffffffffunlock|r, |cffffffffscale|r <0.5-2.0>, |cffffffffvis|r <always|combat|target>, |cffffffffminimap|r (toggle button), |cffffffffspec|r, |cffffffffreset|r.")
end

function ns:InitDB()
    CLC_LOCKDB = MergeDefaults(CLC_LOCKDB, ns.defaults)
    ns.db = CLC_LOCKDB
end

-- Auto-detect active Warlock spec via active Dual Spec talent group + spellbook failsafe
function ns:DetectSpec(silent)
    local activeGroup = (GetActiveTalentGroup and GetActiveTalentGroup(false, false)) or 1
    local _, _, affliPts = GetTalentTabInfo(1, false, false, activeGroup)
    local _, _, demoPts = GetTalentTabInfo(2, false, false, activeGroup)
    local _, _, destroPts = GetTalentTabInfo(3, false, false, activeGroup)

    affliPts = tonumber(affliPts) or 0
    demoPts = tonumber(demoPts) or 0
    destroPts = tonumber(destroPts) or 0

    local totalPts = affliPts + demoPts + destroPts
    local detected = ns.spec or "DEMONOLOGY"
    local source = "TALENTS"

    if totalPts > 0 then
        if demoPts >= affliPts and demoPts >= destroPts then
            detected = "DEMONOLOGY"
        elseif affliPts >= demoPts and affliPts >= destroPts then
            detected = "AFFLICTION"
        else
            detected = "DESTRUCTION"
        end
    else
        -- Talent cache not populated yet: fall back to mutually exclusive spec spells
        source = "SPELLBOOK"
        if PlayerKnowsSpell(47241) or PlayerKnowsSpell(30146) then
            -- Metamorphosis / Summon Felguard
            detected = "DEMONOLOGY"
        elseif PlayerKnowsSpell(48181) or PlayerKnowsSpell(30108) then
            -- Haunt / Unstable Affliction
            detected = "AFFLICTION"
        elseif PlayerKnowsSpell(50796) or PlayerKnowsSpell(17962) then
            -- Chaos Bolt / Conflagrate
            detected = "DESTRUCTION"
        else
            source = "FALLBACK"
        end
    end

    local changed = (ns.spec ~= detected)
    ns.spec = detected
    ns.specSource = source
    ns.activeTalentGroup = activeGroup
    ns.talentPoints = { affliPts, demoPts, destroPts }

    if changed and not silent then
        ns:Print("Active spec detected: |cffffffff" .. detected .. "|r (Group " .. activeGroup .. ": " .. affliPts .. "/" .. demoPts .. "/" .. destroPts .. ")")
    end

    if ns.Rotation and ns.Rotation.CheckTalents then
        ns.Rotation:CheckTalents()
    end
    if ns.UI and ns.UI.OnSpecChanged then
        ns.UI:OnSpecChanged(detected)
    end
    if not ns.testMode then
        if ns.Trackers and ns.Trackers.Update then
            ns.Trackers:Update()
        end
        if ns.Rotation and ns.Rotation.Update then
            ns.Rotation:Update()
        end
        if ns.UI then
            ns.UI:UpdatePetAlert()
            ns.UI:UpdateTTD()
        end
    end

    return detected
end

-- Slash Commands
SLASH_CLCLOCK1 = "/clclock"
SLASH_CLCLOCK2 = "/clcl"
SlashCmdList["CLCLOCK"] = function(input)
    if not ns.isWarlock then
        ns:Print("This addon only activates on Warlock characters.")
        return
    end

    local cmd, arg = strsplit(" ", strtrim(input or ""), 2)
    cmd = strlower(cmd or "")
    arg = arg and strtrim(arg) or nil

    if cmd == "config" or cmd == "options" or cmd == "opt" or cmd == "gui" or cmd == "menu" then
        if ns.Options and ns.Options.Show then
            local tabMap = {
                general = "GENERAL",
                demo = "DEMONOLOGY",
                demonology = "DEMONOLOGY",
                affli = "AFFLICTION",
                affliction = "AFFLICTION",
                destro = "DESTRUCTION",
                destruction = "DESTRUCTION",
            }
            local targetTab = arg and tabMap[strlower(arg)] or nil
            ns.Options:Show(targetTab)
        end
    elseif cmd == "minimap" or cmd == "mm" then
        ns.db.minimap.hide = not ns.db.minimap.hide
        if ns.Options and ns.Options.UpdateMinimapVisibility then
            ns.Options:UpdateMinimapVisibility()
        end
        if ns.Options and ns.Options.RefreshActiveTab then
            ns.Options:RefreshActiveTab()
        end
        ns:Print("Minimap button " .. (ns.db.minimap.hide and "|cffff5555HIDDEN|r" or "|cff00ff00SHOWN|r") .. ".")
    elseif cmd == "lock" then
        ns.db.locked = true
        ns.UI:SetLocked(true)
        if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
        ns:Print("Frame locked (click-through enabled).")
    elseif cmd == "unlock" then
        ns.db.locked = false
        ns.UI:SetLocked(false)
        if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
        ns:Print("Frame unlocked. Drag anywhere on the bar to move it.")
    elseif cmd == "test" then
        ns.testMode = not ns.testMode
        ns.UI:SetTestMode(ns.testMode)
        if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
        ns:Print("Test mode " .. (ns.testMode and "|cff00ff00ENABLED|r" or "|cffff5555DISABLED|r") .. ".")
    elseif cmd == "scale" then
        local num = tonumber(arg)
        if num and num >= 0.5 and num <= 2.0 then
            ns.db.scale = num
            ns.UI:ApplyScale()
            if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
            ns:Print("Scale set to " .. num .. ".")
        else
            ns:Print("Usage: /clclock scale <0.5 - 2.0> (current: " .. ns.db.scale .. ")")
        end
    elseif cmd == "vis" or cmd == "visibility" then
        local mode = arg and strupper(arg) or ""
        if mode == "ALWAYS" or mode == "COMBAT" or mode == "TARGET" then
            ns.db.visibility = mode
            ns.UI:UpdateVisibility()
            if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
            ns:Print("Visibility set to: " .. mode)
        else
            ns:Print("Usage: /clclock vis <always|combat|target> (current: " .. ns.db.visibility .. ")")
        end
    elseif cmd == "reset" then
        ns.db.scale = 1.0
        ns.db.position = { point = "CENTER", relPoint = "CENTER", x = 0, y = -160 }
        ns.UI:ApplyScale()
        ns.UI:ResetPosition()
        if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
        ns:Print("Position and scale reset to default.")
    elseif cmd == "spec" then
        local s = ns:DetectSpec(true)
        local pts = ns.talentPoints or { 0, 0, 0 }
        local grp = ns.activeTalentGroup or 1
        ns:Print("Detected spec: |cffffffff" .. s .. "|r (Group " .. grp .. ": " .. pts[1] .. "/" .. pts[2] .. "/" .. pts[3] .. ", via " .. (ns.specSource or "?") .. ")")
    elseif cmd == "lt" then
        local num = tonumber(arg)
        if num and num >= 1 and num <= 20 then
            ns.db.lifeTapRefresh = num
            if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
            ns:Print("Life Tap buff refresh threshold set to " .. num .. "s.")
        else
            ns:Print("Usage: /clclock lt <1-20> (current: " .. (ns.db.lifeTapRefresh or 5) .. "s)")
        end
    elseif cmd == "mana" then
        local num = tonumber(arg)
        if num and num >= 5 and num <= 80 then
            ns.db.manaThreshold = num
            ns.UI:UpdateManaTick()
            if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
            ns:Print("Life Tap mana threshold set to " .. num .. "%.")
        else
            ns:Print("Usage: /clclock mana <5-80> (current: " .. (ns.db.manaThreshold or 25) .. "%)")
        end
    elseif cmd == "debug" then
        if ns.Trackers then ns.Trackers:RefreshState() end
        local st = ns.state or {}
        local lt = ns.Trackers and ns.Trackers:GetLifeTapBuff()
        local ttdStr = st.targetTTD and string.format("%.1fs", st.targetTTD) or "uncertain"
        ns:Print("--- Debug Snapshot ---")
        ns:Print(string.format("Spec: %s | Combat: %s | Mana: %.1f%% (threshold: %d%%) | AoE: %s",
            tostring(ns.spec), tostring(st.inCombat), st.manaPct or 0, ns.db.manaThreshold or 25, tostring(st.aoeMode)))
        ns:Print(string.format("Target: HP=%.1f%% | Boss=%s | TTD=%s | Lust=%.1fs | Pet=%s (needs=%s) | EngGloves=%s",
            st.targetHP or 0, tostring(st.isBoss), ttdStr, st.lustRemaining or 0,
            tostring(st.hasLivingPet), tostring(st.needsPet), tostring(ns.Trackers and ns.Trackers.hasEngGloves)))
        if lt then
            ns:Print(string.format("Life Tap Buff FOUND: name=%s id=%s dur=%.1fs rem=%.1fs (cutoff: %ds)",
                tostring(lt.name), tostring(lt.spellId), lt.duration or 0, lt.remaining or 0, ns.db.lifeTapRefresh or 5))
        else
            ns:Print("Life Tap Buff: NOT FOUND (cutoff: " .. (ns.db.lifeTapRefresh or 5) .. "s)")
        end
        if ns.Rotation and ns.Rotation.lastQueue then
            for i = 1, 3 do
                local q = ns.Rotation.lastQueue[i]
                if q then
                    ns:Print(string.format("Queue[%d]: %s (%s) -> reason: %s", i, q.name, q.tag, q.reason))
                end
            end
        end
    else
        ns:Print("Commands (v" .. ns.version .. "):")
        ns:Print("  |cffffff00/clclock config|r - Open configuration window (all 3 specs)")
        ns:Print("  |cffffff00/clclock test|r - Toggle test preview (icons, timers, cast bar, TTD, flashing)")
        ns:Print("  |cffffff00/clclock lock|r / |cffffff00unlock|r - Lock or unlock HUD dragging")
        ns:Print("  |cffffff00/clclock scale <0.5-2.0>|r - Resize the HUD frame")
        ns:Print("  |cffffff00/clclock vis <always|combat|target>|r - Set visibility rule")
        ns:Print("  |cffffff00/clclock minimap|r - Show or hide the Metamorphosis minimap button")
        ns:Print("  |cffffff00/clclock lt <1-20>|r / |cffffff00mana <5-80>|r - Tune Life Tap thresholds")
        ns:Print("  |cffffff00/clclock spec|r / |cffffff00debug|r / |cffffff00reset|r - Diagnostics & reset")
        ns:Print("  |cffffff00Minimap Button:|r Left-click for Config | Right-click to Lock/Unlock | Drag to move.")
    end
end

-- Event & Update Driver
local driver = CreateFrame("Frame", "CLC_LOCK_Driver")
driver:RegisterEvent("ADDON_LOADED")

local logicElapsed = 0
local LOGIC_INTERVAL = 0.08 -- ~12.5 Hz updates for trackers & rotation
local pendingSpecCheck = nil
local pendingAnnounce = nil
local hasAnnounced = false

driver:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then return end
        self:UnregisterEvent("ADDON_LOADED")

        -- Hard Warlock-only guard: stay completely dormant on all other classes
        if not ns.isWarlock then
            return
        end

        ns:InitDB()
        ns.UI:Initialize()

        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("PLAYER_TALENT_UPDATE")
        self:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
        self:RegisterEvent("CHARACTER_POINTS_CHANGED")
        self:RegisterEvent("SPELLS_CHANGED")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:RegisterEvent("PLAYER_TARGET_CHANGED")
        self:RegisterEvent("UNIT_MANA")
        self:RegisterEvent("UNIT_MAXMANA")
        self:RegisterEvent("UNIT_DISPLAYPOWER")
        self:RegisterEvent("UNIT_HEALTH")
        self:RegisterEvent("UNIT_MAXHEALTH")
        self:RegisterEvent("UNIT_PET")
        self:RegisterEvent("UNIT_TARGET")
        self:RegisterEvent("UNIT_SPELLCAST_START")
        self:RegisterEvent("UNIT_SPELLCAST_STOP")
        self:RegisterEvent("UNIT_SPELLCAST_FAILED")
        self:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
        self:RegisterEvent("UNIT_SPELLCAST_DELAYED")
        self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
        self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
        self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_UPDATE")
        self:RegisterEvent("UNIT_SPELLCAST_INTERRUPTIBLE")
        self:RegisterEvent("UNIT_SPELLCAST_NOT_INTERRUPTIBLE")

        self:SetScript("OnUpdate", function(_, elapsed)
            -- Delayed post-login spec sync once server finishes sending talent data
            if pendingSpecCheck then
                pendingSpecCheck = pendingSpecCheck - elapsed
                if pendingSpecCheck <= 0 then
                    pendingSpecCheck = nil
                    ns:DetectSpec(true)
                end
            end

            -- Delayed General-tab load announcement (fires once after entering world & other addons settle)
            if pendingAnnounce then
                pendingAnnounce = pendingAnnounce - elapsed
                if pendingAnnounce <= 0 then
                    pendingAnnounce = nil
                    hasAnnounced = true
                    ns:DetectSpec(true)
                    ns:AnnounceLoaded()
                end
            end

            -- Smooth flash animations + Target Cast Bar progress every frame
            if ns.UI and ns.UI.frame and ns.UI.frame:IsShown() then
                ns.UI:TickFlash(elapsed)
                ns.UI:TickTargetCastBar(elapsed)
            end

            logicElapsed = logicElapsed + elapsed
            if logicElapsed < LOGIC_INTERVAL then return end
            logicElapsed = 0

            if ns.testMode then return end

            -- Hooks for Trackers, Rotation, and HUD state widgets
            if ns.Trackers and ns.Trackers.Update then
                ns.Trackers:Update()
            end
            if ns.Rotation and ns.Rotation.Update then
                ns.Rotation:Update()
            end
            if ns.UI then
                ns.UI:UpdateExecute()
                ns.UI:UpdateTTD()
                ns.UI:UpdatePetAlert()
            end
        end)

    elseif event == "PLAYER_ENTERING_WORLD" then
        ns.inCombat = InCombatLockdown() and true or false
        ns:DetectSpec(true)
        pendingSpecCheck = 1.5
        if not hasAnnounced then
            pendingAnnounce = 3.0
        end
        ns.UI:UpdateMana()
        ns.UI:UpdateExecute()
        ns.UI:UpdateTTD()
        ns.UI:UpdatePetAlert()
        ns.UI:UpdateTargetCastBar()
        ns.UI:UpdateVisibility()

    elseif event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "CHARACTER_POINTS_CHANGED" or event == "SPELLS_CHANGED" then
        ns:DetectSpec(event == "SPELLS_CHANGED")
        ns.UI:UpdateExecute()
        ns.UI:UpdatePetAlert()

    elseif event == "PLAYER_REGEN_DISABLED" then
        ns.inCombat = true
        ns.UI:UpdateVisibility()
        ns.UI:UpdatePetAlert()

    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.inCombat = false
        ns.UI:UpdateExecute()
        ns.UI:UpdateTTD()
        ns.UI:UpdatePetAlert()
        ns.UI:UpdateVisibility()

    elseif event == "PLAYER_TARGET_CHANGED" then
        ns.UI:UpdateExecute()
        ns.UI:UpdateTTD()
        ns.UI:UpdateTargetCastBar()
        ns.UI:UpdateVisibility()

    elseif event == "UNIT_MANA" or event == "UNIT_MAXMANA" or event == "UNIT_DISPLAYPOWER" then
        if arg1 == "player" then
            ns.UI:UpdateMana()
        end

    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        if arg1 == "target" then
            ns.UI:UpdateExecute()
        elseif arg1 == "pet" then
            ns.UI:UpdatePetAlert()
        end

    elseif event == "UNIT_PET" then
        if arg1 == "player" then
            ns.UI:UpdatePetAlert()
        end

    elseif event == "UNIT_TARGET" then
        if arg1 == "target" then
            ns.UI:UpdateTargetCastTarget()
        end

    elseif event == "UNIT_SPELLCAST_START"
        or event == "UNIT_SPELLCAST_STOP"
        or event == "UNIT_SPELLCAST_FAILED"
        or event == "UNIT_SPELLCAST_INTERRUPTED"
        or event == "UNIT_SPELLCAST_DELAYED"
        or event == "UNIT_SPELLCAST_CHANNEL_START"
        or event == "UNIT_SPELLCAST_CHANNEL_STOP"
        or event == "UNIT_SPELLCAST_CHANNEL_UPDATE"
        or event == "UNIT_SPELLCAST_INTERRUPTIBLE"
        or event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" then
        if arg1 == "target" then
            ns.UI:UpdateTargetCastBar()
        end
    end
end)
