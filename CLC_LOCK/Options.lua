local addonName, ns = ...
if not ns.isWarlock then return end

local Options = {}
ns.Options = Options

local floor = math.floor
local format = string.format
local cos = math.cos
local sin = math.sin
local rad = math.rad
local deg = math.deg
local atan2 = math.atan2

-- Ordered tracker catalog organized by category for clean 2-level 3.3.5a dropdowns
local TRACKER_CATEGORIES = {
    {
        id = "DEBUFFS",
        label = "Target Debuffs",
        items = {
            { key = "CORRUPTION",          label = "Corruption" },
            { key = "IMMOLATE",            label = "Immolate" },
            { key = "UNSTABLE_AFFLICTION", label = "Unstable Affliction" },
            { key = "HAUNT",               label = "Haunt" },
            { key = "CURSE",               label = "Active Curse (Auto)" },
            { key = "CURSE_DOOM",          label = "Curse of Doom" },
            { key = "CURSE_AGONY",         label = "Curse of Agony" },
            { key = "CURSE_ELEMENTS",      label = "Curse of the Elements" },
            { key = "SHADOW_MASTERY",      label = "Shadow Mastery (Crit)" },
            { key = "SHADOW_EMBRACE",      label = "Shadow Embrace" },
        },
    },
    {
        id = "BUFFS",
        label = "Self Buffs & Procs",
        items = {
            { key = "LIFE_TAP",      label = "Life Tap (Glyph Buff)" },
            { key = "DECIMATION",    label = "Decimation Proc" },
            { key = "MOLTEN_CORE",   label = "Molten Core Proc" },
            { key = "ERADICATION",   label = "Eradication Proc" },
            { key = "SHADOW_TRANCE", label = "Shadow Trance (Nightfall)" },
            { key = "BACKDRAFT",     label = "Backdraft Proc" },
            { key = "FEL_ARMOR",     label = "Fel Armor" },
            { key = "PET",           label = "Living Pet Status" },
        },
    },
    {
        id = "COOLDOWNS",
        label = "Cooldowns & Items",
        items = {
            { key = "METAMORPHOSIS",       label = "Metamorphosis" },
            { key = "IMMOLATION_AURA",     label = "Immolation Aura" },
            { key = "DEMONIC_EMPOWERMENT", label = "Demonic Empowerment" },
            { key = "CONFLAGRATE",         label = "Conflagrate" },
            { key = "CHAOS_BOLT",          label = "Chaos Bolt" },
            { key = "ENG_GLOVES",          label = "Engineering Gloves (Slot 10)" },
            { key = "POTION",              label = "Combat Potion" },
            { key = "TRINKET_1",           label = "Trinket 1 (Top)" },
            { key = "TRINKET_2",           label = "Trinket 2 (Bottom)" },
            { key = "RACIAL",              label = "Racial Cooldown" },
        },
    },
}

local TRACKER_LABELS = { NONE = "(Empty / Hidden)" }
for _, cat in ipairs(TRACKER_CATEGORIES) do
    for _, item in ipairs(cat.items) do
        TRACKER_LABELS[item.key] = item.label
    end
end

local VISIBILITY_OPTIONS = {
    { key = "ALWAYS", label = "Always Show" },
    { key = "COMBAT", label = "In Combat Only" },
    { key = "TARGET", label = "Combat or Hostile Target" },
}

local POTION_OPTIONS = {
    { key = "WILD_MAGIC", label = "Potion of Wild Magic" },
    { key = "SPEED",      label = "Potion of Speed" },
}

local CURSE_OPTIONS = {
    { key = "DOOM",     label = "Curse of Doom" },
    { key = "AGONY",    label = "Curse of Agony" },
    { key = "ELEMENTS", label = "Curse of the Elements" },
}

local SPEC_TABS = {
    { id = "GENERAL",     label = "General" },
    { id = "DEMONOLOGY",  label = "Demonology" },
    { id = "AFFLICTION",  label = "Affliction" },
    { id = "DESTRUCTION", label = "Destruction" },
}

local function GetOptionLabel(list, key)
    for _, opt in ipairs(list) do
        if opt.key == key then
            return opt.label
        end
    end
    return tostring(key or "")
end

local function ApplyLiveRefresh()
    if ns.UI then
        ns.UI:UpdateManaTick()
        ns.UI:UpdateMana()
        if ns.testMode then
            ns.UI:SetTestMode(true)
        else
            ns.UI:UpdateExecute()
            ns.UI:UpdateTTD()
            ns.UI:UpdatePetAlert()
            ns.UI:UpdateTargetCastBar()
            ns.UI:UpdateVisibility()
        end
    end
    if not ns.testMode then
        if ns.Trackers and ns.Trackers.Update then
            ns.Trackers:Update()
        end
        if ns.Rotation and ns.Rotation.Update then
            ns.Rotation:Update()
        end
    end
end

-- === MINIMAP BUTTON (Metamorphosis Icon, Saved Position) ===

local MINIMAP_RADIUS = 80

function Options:UpdateMinimapPosition()
    if not self.minimapBtn then return end
    local angle = (ns.db and ns.db.minimap and ns.db.minimap.angle) or 225
    local a = rad(angle)
    local x = cos(a) * MINIMAP_RADIUS
    local y = sin(a) * MINIMAP_RADIUS
    self.minimapBtn:ClearAllPoints()
    self.minimapBtn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function Options:UpdateMinimapVisibility()
    if not self.minimapBtn then return end
    if ns.db and ns.db.minimap and ns.db.minimap.hide then
        self.minimapBtn:Hide()
    else
        self.minimapBtn:Show()
    end
end

function Options:CreateMinimapButton()
    if self.minimapBtn then return end

    local btn = CreateFrame("Button", "CLC_LOCK_MinimapButton", Minimap)
    btn:SetWidth(31)
    btn:SetHeight(31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:SetMovable(true)
    btn:EnableMouse(true)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetWidth(20)
    bg:SetHeight(20)
    bg:SetPoint("CENTER", btn, "CENTER", 0, 0)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    local metaIcon = (ns.GetSpellIcon and ns:GetSpellIcon(47241)) or "Interface\\Icons\\Spell_Shadow_DemonForm"
    icon:SetTexture(metaIcon)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon:SetWidth(18)
    icon:SetHeight(18)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 1)
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetWidth(53)
    border:SetHeight(53)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)

    btn:SetScript("OnMouseDown", function(self)
        self.icon:SetPoint("CENTER", self, "CENTER", 1, 0)
    end)

    btn:SetScript("OnMouseUp", function(self)
        self.icon:SetPoint("CENTER", self, "CENTER", 0, 1)
    end)

    btn:SetScript("OnDragStart", function(self)
        self.isDragging = true
        self:LockHighlight()
        self:SetScript("OnUpdate", function()
            local mx, my = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            mx = mx / scale
            my = my / scale
            local cx, cy = Minimap:GetCenter()
            local angle = deg(atan2(my - cy, mx - cx))
            if angle < 0 then angle = angle + 360 end
            ns.db.minimap.angle = floor(angle + 0.5)
            Options:UpdateMinimapPosition()
        end)
    end)

    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self:UnlockHighlight()
        self.isDragging = false
        self.icon:SetPoint("CENTER", self, "CENTER", 0, 1)
    end)

    btn:SetScript("OnClick", function(self, button)
        if self.isDragging then return end
        if button == "LeftButton" then
            Options:Toggle()
        elseif button == "RightButton" then
            ns.db.locked = not ns.db.locked
            if ns.UI then ns.UI:SetLocked(ns.db.locked) end
            Options:RefreshActiveTab()
            ns:Print(ns.db.locked and "Frame locked (click-through enabled)." or "Frame unlocked. Drag anywhere on the bar to move it.")
        end
    end)

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff9482c9CLC Warlock|r |cff888888v" .. (ns.version or "") .. "|r")
        GameTooltip:AddLine("Active Spec: |cffffffff" .. tostring(ns.spec or "WARLOCK") .. "|r", 0.85, 0.85, 0.85)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cffffff00Left-Click:|r Open / close configuration", 1, 1, 1)
        GameTooltip:AddLine("|cffffff00Right-Click:|r Lock / unlock HUD frame", 1, 1, 1)
        GameTooltip:AddLine("|cffffff00Drag:|r Move minimap button", 1, 1, 1)
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    self.minimapBtn = btn
    self:UpdateMinimapPosition()
    self:UpdateMinimapVisibility()
end

-- === WIDGET HELPERS (3.3.5a Native) ===

local function CreateSectionHeader(parent, text, x, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetText("|cffb49be8" .. text .. "|r")
    return fs
end

local function CreateCheckbox(parent, name, label, tooltip, x, y, getter, setter)
    local cb = CreateFrame("CheckButton", name, parent, "InterfaceOptionsCheckButtonTemplate")
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local textObj = _G[name .. "Text"]
    if textObj then
        textObj:SetText(label)
        textObj:SetFontObject("GameFontHighlightSmall")
    end
    cb:SetScript("OnClick", function(self)
        local checked = self:GetChecked() and true or false
        setter(checked)
        ApplyLiveRefresh()
    end)
    if tooltip then
        cb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label, 1, 1, 1)
            GameTooltip:AddLine(tooltip, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    cb.Refresh = function(self)
        self:SetChecked(getter() and true or false)
    end
    return cb
end

local function CreateSlider(parent, name, label, minVal, maxVal, step, width, x, y, suffix, getter, setter)
    local slider = CreateFrame("Slider", name, parent, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    slider:SetWidth(width)
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)

    local textObj = _G[name .. "Text"]
    local lowObj  = _G[name .. "Low"]
    local highObj = _G[name .. "High"]

    if lowObj then lowObj:SetText(tostring(minVal) .. (suffix or "")) end
    if highObj then highObj:SetText(tostring(maxVal) .. (suffix or "")) end

    local function UpdateTitle(val)
        if not textObj then return end
        if step < 1 then
            textObj:SetText(format("%s: |cffffffff%.2f%s|r", label, val, suffix or ""))
        else
            textObj:SetText(format("%s: |cffffffff%d%s|r", label, floor(val + 0.5), suffix or ""))
        end
    end

    slider:SetScript("OnValueChanged", function(self, value)
        if self.isRefreshing then return end
        local rounded
        if step < 1 then
            rounded = floor((value / step) + 0.5) * step
            rounded = floor(rounded * 100 + 0.5) / 100
        else
            rounded = floor(value + 0.5)
        end
        UpdateTitle(rounded)
        setter(rounded)
        ApplyLiveRefresh()
    end)

    slider.Refresh = function(self)
        self.isRefreshing = true
        local v = getter()
        if v < minVal then v = minVal end
        if v > maxVal then v = maxVal end
        self:SetValue(v)
        UpdateTitle(v)
        self.isRefreshing = false
    end

    return slider
end

local function CreateSimpleDropdown(parent, name, labelText, optionList, width, x, y, getter, setter)
    local lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    lbl:SetText(labelText)

    local dd = CreateFrame("Frame", name, parent, "UIDropDownMenuTemplate")
    dd:SetPoint("TOPLEFT", parent, "TOPLEFT", x - 16, y - 14)
    UIDropDownMenu_SetWidth(dd, width)
    UIDropDownMenu_JustifyText(dd, "LEFT")

    UIDropDownMenu_Initialize(dd, function(self, level)
        local current = getter()
        for _, opt in ipairs(optionList) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = opt.label
            info.value = opt.key
            info.checked = (opt.key == current)
            info.func = function()
                setter(opt.key)
                UIDropDownMenu_SetText(dd, opt.label)
                ApplyLiveRefresh()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)

    dd.Refresh = function(self)
        UIDropDownMenu_SetText(self, GetOptionLabel(optionList, getter()))
    end

    return dd
end

local function CreateTrackerDropdown(parent, name, slotIndex, specKey, x, y)
    local lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 6)
    lbl:SetWidth(46)
    lbl:SetJustifyH("LEFT")
    lbl:SetText(format("Slot %d:", slotIndex))

    local dd = CreateFrame("Frame", name, parent, "UIDropDownMenuTemplate")
    dd:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 36, y)
    UIDropDownMenu_SetWidth(dd, 172)
    UIDropDownMenu_JustifyText(dd, "LEFT")

    UIDropDownMenu_Initialize(dd, function(self, level)
        local current = ns.db.trackers[specKey][slotIndex] or "NONE"

        if level == 1 then
            local noneInfo = UIDropDownMenu_CreateInfo()
            noneInfo.text = TRACKER_LABELS.NONE
            noneInfo.value = "NONE"
            noneInfo.checked = (current == "NONE")
            noneInfo.func = function()
                ns.db.trackers[specKey][slotIndex] = "NONE"
                UIDropDownMenu_SetText(dd, TRACKER_LABELS.NONE)
                CloseDropDownMenus()
                ApplyLiveRefresh()
            end
            UIDropDownMenu_AddButton(noneInfo, 1)

            for _, cat in ipairs(TRACKER_CATEGORIES) do
                local catInfo = UIDropDownMenu_CreateInfo()
                catInfo.text = cat.label
                catInfo.value = cat.id
                catInfo.hasArrow = true
                catInfo.notCheckable = true
                UIDropDownMenu_AddButton(catInfo, 1)
            end

        elseif level == 2 then
            local catId = UIDROPDOWNMENU_MENU_VALUE
            for _, cat in ipairs(TRACKER_CATEGORIES) do
                if cat.id == catId then
                    for _, item in ipairs(cat.items) do
                        local itemInfo = UIDropDownMenu_CreateInfo()
                        itemInfo.text = item.label
                        itemInfo.value = item.key
                        itemInfo.checked = (current == item.key)
                        itemInfo.func = function()
                            ns.db.trackers[specKey][slotIndex] = item.key
                            UIDropDownMenu_SetText(dd, item.label)
                            CloseDropDownMenus()
                            ApplyLiveRefresh()
                        end
                        UIDropDownMenu_AddButton(itemInfo, 2)
                    end
                    break
                end
            end
        end
    end)

    dd.Refresh = function(self)
        local key = ns.db.trackers[specKey][slotIndex] or "NONE"
        UIDropDownMenu_SetText(self, TRACKER_LABELS[key] or key)
    end

    return dd
end

-- === TAB BUILDERS ===

function Options:BuildGeneralTab(pane)
    local controls = {}

    CreateSectionHeader(pane, "Frame & Display", 14, -12)

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_LOCK_Opt_Lock", "Lock Frame (Click-Through)",
        "Prevent accidental dragging and make the HUD click-through.",
        12, -34,
        function() return ns.db.locked end,
        function(v)
            ns.db.locked = v
            if ns.UI then ns.UI:SetLocked(v) end
        end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_LOCK_Opt_Minimap", "Show Minimap Button",
        "Display the Metamorphosis minimap button (Left-click for Config, Right-click to Lock/Unlock, Drag to move).",
        12, -60,
        function() return not (ns.db.minimap and ns.db.minimap.hide) end,
        function(v)
            ns.db.minimap.hide = not v
            Options:UpdateMinimapVisibility()
        end
    )

    controls[#controls + 1] = CreateSimpleDropdown(
        pane, "CLC_LOCK_Opt_Visibility", "Visibility Rule:",
        VISIBILITY_OPTIONS, 200, 14, -96,
        function() return ns.db.visibility or "ALWAYS" end,
        function(v) ns.db.visibility = v end
    )

    controls[#controls + 1] = CreateSlider(
        pane, "CLC_LOCK_Opt_Scale", "Frame Scale",
        0.5, 2.0, 0.05, 220, 16, -162, "x",
        function() return ns.db.scale or 1.0 end,
        function(v)
            ns.db.scale = v
            if ns.UI then ns.UI:ApplyScale() end
        end
    )

    controls[#controls + 1] = CreateSimpleDropdown(
        pane, "CLC_LOCK_Opt_Potion", "Tracked Combat Potion:",
        POTION_OPTIONS, 200, 14, -210,
        function() return ns.db.potionChoice or "WILD_MAGIC" end,
        function(v) ns.db.potionChoice = v end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_LOCK_Opt_MageCrit", "Respect Mage Scorch / Winter's Chill",
        "Skip Shadow Mastery prompts when a Fire or Frost Mage is already keeping the +5% spell crit debuff active.",
        12, -266,
        function() return ns.db.respectMageCrit end,
        function(v) ns.db.respectMageCrit = v end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_LOCK_Opt_TargetCastBar", "Show Target Cast Bar & Cast Target",
        "Display an auto-hiding cast bar above the HUD with the boss's current target beside it (flashes red if targeting you).",
        12, -296,
        function() return ns.db.showTargetCastBar ~= false end,
        function(v) ns.db.showTargetCastBar = v end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_LOCK_Opt_ShowTTD", "Show Time-To-Die (TTD) Badge",
        "Display a Heroism/Bloodlust-adjusted Time-To-Die readout beneath the Execute badge once the estimate is certain.",
        12, -326,
        function() return ns.db.showTTD ~= false end,
        function(v) ns.db.showTTD = v end
    )

    -- Right Column: Core Rotation Thresholds
    CreateSectionHeader(pane, "Core Rotation Thresholds", 296, -12)

    controls[#controls + 1] = CreateSlider(
        pane, "CLC_LOCK_Opt_ManaCut", "Life Tap Mana Threshold",
        5, 80, 1, 225, 298, -48, "%",
        function() return ns.db.manaThreshold or 25 end,
        function(v) ns.db.manaThreshold = v end
    )

    controls[#controls + 1] = CreateSlider(
        pane, "CLC_LOCK_Opt_LTRefresh", "Life Tap Glyph Refresh",
        1, 20, 1, 225, 298, -108, "s",
        function() return ns.db.lifeTapRefresh or 5 end,
        function(v) ns.db.lifeTapRefresh = v end
    )

    controls[#controls + 1] = CreateSlider(
        pane, "CLC_LOCK_Opt_SMThresh", "Shadow Mastery Refresh (Boss/Add)",
        1, 25, 1, 225, 298, -168, "s",
        function() return ns.db.shadowMasteryThreshold or 10 end,
        function(v) ns.db.shadowMasteryThreshold = v end
    )

    -- Quick Reference Card
    local noteBox = CreateFrame("Frame", nil, pane)
    noteBox:SetPoint("TOPLEFT", pane, "TOPLEFT", 296, -218)
    noteBox:SetWidth(240)
    noteBox:SetHeight(112)
    noteBox:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 10,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    noteBox:SetBackdropColor(0.08, 0.06, 0.12, 0.85)
    noteBox:SetBackdropBorderColor(0.42, 0.34, 0.60, 0.8)

    local noteText = noteBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    noteText:SetPoint("TOPLEFT", noteBox, "TOPLEFT", 10, -10)
    noteText:SetPoint("BOTTOMRIGHT", noteBox, "BOTTOMRIGHT", -10, 10)
    noteText:SetJustifyH("LEFT")
    noteText:SetJustifyV("TOP")
    noteText:SetText(
        "|cffb49be8Auto-Spec & AoE Mode:|r\n" ..
        "Specs swap on Dual Spec. Seed, Hellfire, or Rain of Fire enters AoE Mode (Life Tap + Boss SM only).\n\n" ..
        "|cffb49be8Curse of Doom & TTD:|r\n" ..
        "Suggested on bosses with >= 65s TTD (Lust-adjusted). Manual curses are never overwritten."
    )

    pane.controls = controls
end

function Options:BuildSpecTab(pane, specKey, specTitle)
    local controls = {}

    -- Top Rotation Settings Row
    CreateSectionHeader(pane, specTitle .. " Rotation Settings", 14, -10)

    controls[#controls + 1] = CreateSimpleDropdown(
        pane, "CLC_LOCK_Opt_Curse_" .. specKey, "Preferred Curse:",
        CURSE_OPTIONS, 185, 14, -30,
        function() return (ns.db.preferredCurse and ns.db.preferredCurse[specKey]) or "DOOM" end,
        function(v)
            ns.db.preferredCurse[specKey] = v
        end
    )

    if specKey == "DEMONOLOGY" then
        controls[#controls + 1] = CreateSlider(
            pane, "CLC_LOCK_Opt_DemoBurn", "Under-HP% Burn Cutoff (Skip DoTs)",
            0, 35, 1, 235, 296, -40, "%",
            function() return ns.db.demoBurnCutoff or 20 end,
            function(v) ns.db.demoBurnCutoff = v end
        )
        controls[#controls + 1] = CreateCheckbox(
            pane, "CLC_LOCK_Opt_DemoEmp", "Track & Suggest Demonic Empowerment",
            "Suggest Demonic Empowerment off-GCD in combat and show its tracker slot whenever talented with a living pet.",
            292, -68,
            function() return ns.db.trackDemonicEmpowerment ~= false end,
            function(v) ns.db.trackDemonicEmpowerment = v end
        )
    elseif specKey == "AFFLICTION" then
        controls[#controls + 1] = CreateSlider(
            pane, "CLC_LOCK_Opt_HauntCut", "Haunt Refresh",
            1, 6, 1, 114, 286, -42, "s",
            function() return ns.db.affliHauntRefresh or 3 end,
            function(v) ns.db.affliHauntRefresh = v end
        )
        controls[#controls + 1] = CreateSlider(
            pane, "CLC_LOCK_Opt_CorrDanger", "Corr. Rescue",
            1, 8, 1, 114, 418, -42, "s",
            function() return ns.db.affliCorruptionDanger or 4 end,
            function(v) ns.db.affliCorruptionDanger = v end
        )
    else
        local info = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        info:SetPoint("TOPLEFT", pane, "TOPLEFT", 286, -38)
        info:SetWidth(250)
        info:SetJustifyH("LEFT")
        info:SetText("|cffaaaaaaMaintains Immolate, Conflagrate, Chaos Bolt, Curse, Life Tap, and Shadow Mastery (if talented).|r")
    end

    -- Subtle divider between Rotation Settings and 12-Slot Tracker Grid
    local sep = pane:CreateTexture(nil, "ARTWORK")
    sep:SetTexture(0.50, 0.40, 0.70, 0.40)
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", pane, "TOPLEFT", 12, -98)
    sep:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -12, -98)

    -- 12 Configurable Tracker Slots (Left 1-6 | Right 7-12)
    CreateSectionHeader(pane, "Left Grid â€” Slots 1â€“6 (Target Debuffs)", 14, -106)
    CreateSectionHeader(pane, "Right Grid â€” Slots 7â€“12 (Buffs & CDs)", 286, -106)

    for i = 1, 6 do
        local rowY = -126 - ((i - 1) * 34)
        controls[#controls + 1] = CreateTrackerDropdown(
            pane, "CLC_LOCK_Opt_" .. specKey .. "_Slot" .. i, i, specKey, 14, rowY
        )
    end

    for i = 7, 12 do
        local rowY = -126 - ((i - 7) * 34)
        controls[#controls + 1] = CreateTrackerDropdown(
            pane, "CLC_LOCK_Opt_" .. specKey .. "_Slot" .. i, i, specKey, 286, rowY
        )
    end

    -- Per-Spec Reset Button
    local resetBtn = CreateFrame("Button", nil, pane, "UIPanelButtonTemplate")
    resetBtn:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -12, 10)
    resetBtn:SetWidth(205)
    resetBtn:SetHeight(22)
    resetBtn:SetText("Reset " .. specTitle .. " Slots to Default")
    resetBtn:SetScript("OnClick", function()
        local def = ns.defaults.trackers[specKey]
        if def then
            for i = 1, 12 do
                ns.db.trackers[specKey][i] = def[i]
            end
        end
        Options:RefreshActiveTab()
        ApplyLiveRefresh()
        ns:Print(specTitle .. " tracker slots reset to default.")
    end)

    pane.controls = controls
end

-- === MAIN CONFIG FRAME ===

function Options:SelectTab(tabId)
    self.activeTab = tabId
    CloseDropDownMenus()

    for id, pane in pairs(self.panes) do
        if id == tabId then
            pane:Show()
        else
            pane:Hide()
        end
    end

    for id, btn in pairs(self.tabButtons) do
        if id == tabId then
            btn:SetBackdropColor(0.26, 0.19, 0.42, 1.0)
            btn:SetBackdropBorderColor(0.75, 0.60, 1.00, 1.0)
            btn.label:SetTextColor(1, 0.92, 0.45, 1)
        else
            btn:SetBackdropColor(0.10, 0.08, 0.16, 0.9)
            btn:SetBackdropBorderColor(0.38, 0.30, 0.54, 0.85)
            btn.label:SetTextColor(0.85, 0.85, 0.90, 1)
        end
    end

    self:RefreshActiveTab()
end

function Options:RefreshActiveTab()
    if not self.frame then return end

    if self.specBadge then
        local pts = ns.talentPoints or { 0, 0, 0 }
        self.specBadge:SetText(format("Active Spec: |cffb49be8%s|r (%d/%d/%d)",
            tostring(ns.spec or "DEMONOLOGY"), pts[1] or 0, pts[2] or 0, pts[3] or 0))
    end

    if self.testBtn then
        self.testBtn:SetText(ns.testMode and "Test Mode: ON" or "Test Mode: OFF")
    end

    local pane = self.panes[self.activeTab]
    if pane and pane.controls then
        for _, ctrl in ipairs(pane.controls) do
            if ctrl.Refresh then
                ctrl:Refresh()
            end
        end
    end
end

function Options:BuildWindow()
    if self.frame then return end

    local f = CreateFrame("Frame", "CLC_LOCK_OptionsFrame", UIParent)
    f:SetWidth(590)
    f:SetHeight(510)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 16, edgeSize = 24,
        insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })
    f:SetBackdropColor(0.06, 0.05, 0.09, 0.96)
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetScript("OnShow", function()
        Options:RefreshActiveTab()
    end)
    f:SetScript("OnHide", function()
        CloseDropDownMenus()
    end)
    f:Hide()

    -- Allow pressing Escape to close
    tinsert(UISpecialFrames, "CLC_LOCK_OptionsFrame")
    self.frame = f

    -- Title & Version (from .toc)
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -16)
    title:SetText("|cff9482c9CLC Warlock|r |cff888888v" .. (ns.version or "") .. "|r")

    local specBadge = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    specBadge:SetPoint("TOPRIGHT", f, "TOPRIGHT", -42, -20)
    self.specBadge = specBadge

    local closeX = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeX:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)

    -- Navigation Tabs
    self.tabButtons = {}
    self.panes = {}

    local tabWidth = 132
    local tabGap = 8
    local tabStartX = 18

    for idx, tab in ipairs(SPEC_TABS) do
        local btn = CreateFrame("Button", "CLC_LOCK_OptTab_" .. tab.id, f)
        btn:SetWidth(tabWidth)
        btn:SetHeight(24)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", tabStartX + (idx - 1) * (tabWidth + tabGap), -44)
        btn:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 10,
            insets = { left = 2, right = 2, top = 2, bottom = 2 },
        })
        local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl:SetPoint("CENTER", btn, "CENTER", 0, 0)
        lbl:SetText(tab.label)
        btn.label = lbl
        btn:SetScript("OnClick", function()
            Options:SelectTab(tab.id)
        end)
        self.tabButtons[tab.id] = btn

        -- Corresponding content pane
        local pane = CreateFrame("Frame", "CLC_LOCK_OptPane_" .. tab.id, f)
        pane:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -72)
        pane:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 44)
        pane:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        pane:SetBackdropColor(0.04, 0.03, 0.06, 0.90)
        pane:SetBackdropBorderColor(0.38, 0.30, 0.54, 0.9)
        pane:Hide()
        self.panes[tab.id] = pane
    end

    self:BuildGeneralTab(self.panes.GENERAL)
    self:BuildSpecTab(self.panes.DEMONOLOGY,  "DEMONOLOGY",  "Demonology")
    self:BuildSpecTab(self.panes.AFFLICTION,  "AFFLICTION",  "Affliction")
    self:BuildSpecTab(self.panes.DESTRUCTION, "DESTRUCTION", "Destruction")

    -- Footer Controls
    local testBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    testBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 14)
    testBtn:SetWidth(128)
    testBtn:SetHeight(22)
    testBtn:SetText("Test Mode: OFF")
    testBtn:SetScript("OnClick", function()
        ns.testMode = not ns.testMode
        if ns.UI then ns.UI:SetTestMode(ns.testMode) end
        Options:RefreshActiveTab()
    end)
    self.testBtn = testBtn

    local resetPosBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    resetPosBtn:SetPoint("LEFT", testBtn, "RIGHT", 8, 0)
    resetPosBtn:SetWidth(156)
    resetPosBtn:SetHeight(22)
    resetPosBtn:SetText("Reset Position & Scale")
    resetPosBtn:SetScript("OnClick", function()
        ns.db.scale = 1.0
        ns.db.position = { point = "CENTER", relPoint = "CENTER", x = 0, y = -160 }
        if ns.UI then
            ns.UI:ApplyScale()
            ns.UI:ResetPosition()
        end
        Options:RefreshActiveTab()
        ns:Print("Position and scale reset to default.")
    end)

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 14)
    closeBtn:SetWidth(90)
    closeBtn:SetHeight(22)
    closeBtn:SetText("Close")
    closeBtn:SetScript("OnClick", function()
        f:Hide()
    end)

    self:SelectTab("GENERAL")
end

-- Lightweight Blizzard Interface Options launcher (Esc -> Interface -> AddOns -> CLC Warlock)
function Options:RegisterBlizzardPanel()
    if self.blizzPanel then return end

    local panel = CreateFrame("Frame", "CLC_LOCK_BlizzOptionsPanel", UIParent)
    panel.name = "CLC Warlock"

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("|cff9482c9CLC Warlock|r  |cff888888v" .. (ns.version or "") .. "|r")

    local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    sub:SetWidth(540)
    sub:SetJustifyH("LEFT")
    sub:SetText("Predictive spell-weaving priority queue and 12-slot per-spec tracker for Demonology, Affliction, and Destruction Warlocks.\n\nUse the button below, click the Metamorphosis minimap button, or type /clclock config to open the movable configuration window.")

    local openBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openBtn:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -18)
    openBtn:SetWidth(210)
    openBtn:SetHeight(26)
    openBtn:SetText("Open CLC Warlock Config")
    openBtn:SetScript("OnClick", function()
        HideUIPanel(InterfaceOptionsFrame)
        Options:Show()
    end)

    local testBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    testBtn:SetPoint("LEFT", openBtn, "RIGHT", 12, 0)
    testBtn:SetWidth(150)
    testBtn:SetHeight(26)
    testBtn:SetText("Toggle Test Mode")
    testBtn:SetScript("OnClick", function()
        ns.testMode = not ns.testMode
        if ns.UI then ns.UI:SetTestMode(ns.testMode) end
        Options:RefreshActiveTab()
    end)

    InterfaceOptions_AddCategory(panel)
    self.blizzPanel = panel
end

function Options:Show(tabId)
    if not self.frame then
        self:BuildWindow()
    end
    if tabId and self.panes[tabId] then
        self:SelectTab(tabId)
    else
        self:RefreshActiveTab()
    end
    self.frame:Show()
end

function Options:Toggle()
    if not self.frame then
        self:BuildWindow()
    end
    if self.frame:IsShown() then
        self.frame:Hide()
    else
        self:Show()
    end
end

-- Initialize Blizzard Interface Options entry & Minimap button once SavedVariables are ready
local initFrame = CreateFrame("Frame", "CLC_LOCK_OptionsInit")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    Options:RegisterBlizzardPanel()
    Options:CreateMinimapButton()
end)
