local addonName, ns = ...
local UI = {}
ns.UI = UI

local floor = math.floor
local sin = math.sin
local format = string.format

-- Frame geometry (~35% wider than standard CLC frames: 366 x 108)
-- Left Grid (3x2 = 110x72) | Center Priority (72 + 4 + 34 = 110x72) | Right Grid (3x2 = 110x72)
local FRAME_WIDTH = 366
local FRAME_HEIGHT = 108
local PAD = 8
local ZONE_GAP = 10
local ICON_GAP = 4
local TRACKER_SIZE = 34
local PRIMARY_SIZE = 72
local SECONDARY_SIZE = 34
local BAR_HEIGHT = 18

-- Flash presets: color (r,g,b) and pulse speed
local FLASH_STYLES = {
    READY  = { r = 1.00, g = 0.88, b = 0.25, speed = 7.5 },  -- Cast-queue gold pulse
    URGENT = { r = 1.00, g = 0.20, b = 0.15, speed = 13.0 }, -- Urgent red pulse (Haunt <=3s, Shadow Mastery <10s, Corruption danger)
    PROC   = { r = 1.00, g = 0.55, b = 0.10, speed = 10.0 }, -- Proc orange pulse (Molten Core / Decimation / Nightfall)
}

UI.priorityButtons = {}
UI.trackerButtons = {}
UI.flashTime = 0

-- Format remaining timer cleanly for 34x34 icons
local function FormatTime(sec)
    if not sec or sec <= 0 then return "" end
    if sec >= 60 then
        return format("%dm", floor(sec / 60 + 0.5))
    elseif sec >= 10 then
        return format("%d", floor(sec + 0.5))
    else
        return format("%.1f", sec)
    end
end

-- Create a crisp 2px 4-edge glowing border + subtle inner highlight for 3.3.5a
local function CreateGlowOverlay(parent)
    local glow = CreateFrame("Frame", nil, parent)
    glow:SetPoint("TOPLEFT", parent, "TOPLEFT", -2, 2)
    glow:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 2, -2)
    glow:SetFrameLevel(parent:GetFrameLevel() + 4)

    local thickness = 2.5
    local top = glow:CreateTexture(nil, "OVERLAY")
    top:SetTexture(1, 1, 1, 1)
    top:SetBlendMode("ADD")
    top:SetPoint("TOPLEFT", glow, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", glow, "TOPRIGHT", 0, 0)
    top:SetHeight(thickness)

    local bottom = glow:CreateTexture(nil, "OVERLAY")
    bottom:SetTexture(1, 1, 1, 1)
    bottom:SetBlendMode("ADD")
    bottom:SetPoint("BOTTOMLEFT", glow, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", glow, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(thickness)

    local left = glow:CreateTexture(nil, "OVERLAY")
    left:SetTexture(1, 1, 1, 1)
    left:SetBlendMode("ADD")
    left:SetPoint("TOPLEFT", glow, "TOPLEFT", 0, -thickness)
    left:SetPoint("BOTTOMLEFT", glow, "BOTTOMLEFT", 0, thickness)
    left:SetWidth(thickness)

    local right = glow:CreateTexture(nil, "OVERLAY")
    right:SetTexture(1, 1, 1, 1)
    right:SetBlendMode("ADD")
    right:SetPoint("TOPRIGHT", glow, "TOPRIGHT", 0, -thickness)
    right:SetPoint("BOTTOMRIGHT", glow, "BOTTOMRIGHT", 0, thickness)
    right:SetWidth(thickness)

    local wash = glow:CreateTexture(nil, "OVERLAY")
    wash:SetTexture(1, 1, 1, 1)
    wash:SetBlendMode("ADD")
    wash:SetPoint("TOPLEFT", parent, "TOPLEFT", 1, -1)
    wash:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -1, 1)

    glow.edges = { top, bottom, left, right }
    glow.wash = wash
    glow:Hide()

    function glow:SetGlowColor(r, g, b, alpha)
        for i = 1, 4 do
            self.edges[i]:SetVertexColor(r, g, b, alpha)
        end
        self.wash:SetVertexColor(r, g, b, alpha * 0.22)
    end

    return glow
end

-- Create an individual icon slot (used for both priority buttons and tracker buttons)
local function CreateIconButton(parent, name, size, isPrimary)
    local btn = CreateFrame("Frame", name, parent)
    btn:SetWidth(size)
    btn:SetHeight(size)

    -- Dark border backing
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture(0, 0, 0, 0.85)
    bg:SetAllPoints(btn)
    btn.bg = bg

    -- Spell icon texture (cropped slightly to remove Blizzard's muddy outer bevel)
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    btn.icon = icon

    -- Cooldown spiral
    local cd = CreateFrame("Cooldown", name .. "_Cooldown", btn, "CooldownFrameTemplate")
    cd:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
    cd:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
    btn.cooldown = cd

    -- Text overlay frame (sits above cooldown spiral so timers stay readable)
    local textLayer = CreateFrame("Frame", nil, btn)
    textLayer:SetAllPoints(btn)
    textLayer:SetFrameLevel(cd:GetFrameLevel() + 2)

    -- Center timer text
    local timerText = textLayer:CreateFontString(nil, "OVERLAY")
    timerText:SetFont("Fonts\\FRIZQT__.TTF", isPrimary and 16 or 12, "OUTLINE")
    timerText:SetPoint("CENTER", textLayer, "CENTER", 0, 0)
    timerText:SetTextColor(1, 1, 1, 1)
    btn.timerText = timerText

    -- Bottom-right stack count / tag
    local stackText = textLayer:CreateFontString(nil, "OVERLAY")
    stackText:SetFont("Fonts\\FRIZQT__.TTF", isPrimary and 14 or 11, "OUTLINE")
    stackText:SetPoint("BOTTOMRIGHT", textLayer, "BOTTOMRIGHT", -2, 2)
    stackText:SetTextColor(1, 0.9, 0.2, 1)
    btn.stackText = stackText

    -- Top-left mini label (used for queue index or key tag)
    local tagText = textLayer:CreateFontString(nil, "OVERLAY")
    tagText:SetFont("Fonts\\FRIZQT__.TTF", isPrimary and 10 or 9, "OUTLINE")
    tagText:SetPoint("TOPLEFT", textLayer, "TOPLEFT", 2, -2)
    tagText:SetTextColor(0.85, 0.85, 0.95, 0.9)
    btn.tagText = tagText

    -- Flash glow overlay
    btn.glow = CreateGlowOverlay(btn)
    btn.flashMode = nil

    return btn
end

function UI:Initialize()
    local f = CreateFrame("Frame", "CLC_LOCK_MainFrame", UIParent)
    f:SetWidth(FRAME_WIDTH)
    f:SetHeight(FRAME_HEIGHT)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    f:SetBackdropColor(0.06, 0.05, 0.09, 0.88)
    f:SetBackdropBorderColor(0.45, 0.35, 0.65, 0.9)

    f:SetScript("OnDragStart", function(self)
        if not ns.db.locked then
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        ns.db.position = {
            point = point,
            relPoint = relPoint,
            x = floor(x + 0.5),
            y = floor(y + 0.5),
        }
    end)

    self.frame = f

    -- Drag banner (only visible while unlocked)
    local dragBar = CreateFrame("Frame", nil, f)
    dragBar:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 2, -1)
    dragBar:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -2, -1)
    dragBar:SetHeight(16)
    dragBar:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    dragBar:SetBackdropColor(0.18, 0.12, 0.28, 0.92)
    dragBar:SetBackdropBorderColor(0.55, 0.42, 0.80, 0.95)
    local dragText = dragBar:CreateFontString(nil, "OVERLAY")
    dragText:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    dragText:SetPoint("CENTER", dragBar, "CENTER", 0, 0)
    dragText:SetText("|cffb49be8CLC Warlock|r - Drag to move (/clclock lock)")
    self.dragBar = dragBar

    -- Subtle vertical dividers separating Left Trackers | Priority Queue | Right Trackers
    local leftDividerX = PAD + (TRACKER_SIZE * 3 + ICON_GAP * 2) + (ZONE_GAP / 2)
    local rightDividerX = leftDividerX + (ZONE_GAP / 2) + (PRIMARY_SIZE + ICON_GAP + SECONDARY_SIZE) + (ZONE_GAP / 2)

    local divL = f:CreateTexture(nil, "ARTWORK")
    divL:SetTexture(0.55, 0.45, 0.75, 0.35)
    divL:SetWidth(1)
    divL:SetHeight(PRIMARY_SIZE)
    divL:SetPoint("TOPLEFT", f, "TOPLEFT", leftDividerX, -PAD)

    local divR = f:CreateTexture(nil, "ARTWORK")
    divR:SetTexture(0.55, 0.45, 0.75, 0.35)
    divR:SetWidth(1)
    divR:SetHeight(PRIMARY_SIZE)
    divR:SetPoint("TOPLEFT", f, "TOPLEFT", rightDividerX, -PAD)

    -- 1. LEFT TRACKER GRID (Slots 1-6: Target Debuffs)
    for i = 1, 6 do
        local col = (i - 1) % 3
        local row = floor((i - 1) / 3)
        local x = PAD + col * (TRACKER_SIZE + ICON_GAP)
        local y = -(PAD + row * (TRACKER_SIZE + ICON_GAP))

        local btn = CreateIconButton(f, "CLC_LOCK_Tracker" .. i, TRACKER_SIZE, false)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
        self.trackerButtons[i] = btn
    end

    -- 2. CENTER PRIORITY QUEUE (Slot 1 = Primary 72x72, Slot 2 = Weave Next 34x34, Slot 3 = Preview 34x34)
    local centerStartX = PAD + (TRACKER_SIZE * 3 + ICON_GAP * 2) + ZONE_GAP

    local p1 = CreateIconButton(f, "CLC_LOCK_Priority1", PRIMARY_SIZE, true)
    p1:SetPoint("TOPLEFT", f, "TOPLEFT", centerStartX, -PAD)
    p1.tagText:SetText("NOW")
    self.priorityButtons[1] = p1

    local p2 = CreateIconButton(f, "CLC_LOCK_Priority2", SECONDARY_SIZE, false)
    p2:SetPoint("TOPLEFT", p1, "TOPRIGHT", ICON_GAP, 0)
    p2.tagText:SetText("2")
    self.priorityButtons[2] = p2

    local p3 = CreateIconButton(f, "CLC_LOCK_Priority3", SECONDARY_SIZE, false)
    p3:SetPoint("TOPLEFT", p2, "BOTTOMLEFT", 0, -ICON_GAP)
    p3.tagText:SetText("3")
    self.priorityButtons[3] = p3

    -- 3. RIGHT TRACKER GRID (Slots 7-12: Self Buffs, Procs, Cooldowns, Gloves, Potion)
    local rightStartX = centerStartX + (PRIMARY_SIZE + ICON_GAP + SECONDARY_SIZE) + ZONE_GAP
    for i = 7, 12 do
        local idx = i - 6
        local col = (idx - 1) % 3
        local row = floor((idx - 1) / 3)
        local x = rightStartX + col * (TRACKER_SIZE + ICON_GAP)
        local y = -(PAD + row * (TRACKER_SIZE + ICON_GAP))

        local btn = CreateIconButton(f, "CLC_LOCK_Tracker" .. i, TRACKER_SIZE, false)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
        self.trackerButtons[i] = btn
    end

    -- 4. BOTTOM ROW: MANA BAR (Left ~240px) + EXECUTE / SPEC BADGE (Right ~104px)
    local bottomY = -(PAD + PRIMARY_SIZE + 6)
    local manaWidth = 240
    local execWidth = FRAME_WIDTH - (PAD * 2) - manaWidth - 6

    local manaBg = CreateFrame("Frame", nil, f)
    manaBg:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, bottomY)
    manaBg:SetWidth(manaWidth)
    manaBg:SetHeight(BAR_HEIGHT)
    manaBg:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    manaBg:SetBackdropColor(0.03, 0.05, 0.12, 0.95)
    manaBg:SetBackdropBorderColor(0.30, 0.42, 0.70, 0.85)

    local manaBar = CreateFrame("StatusBar", "CLC_LOCK_ManaBar", manaBg)
    manaBar:SetPoint("TOPLEFT", manaBg, "TOPLEFT", 2, -2)
    manaBar:SetPoint("BOTTOMRIGHT", manaBg, "BOTTOMRIGHT", -2, 2)
    manaBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    manaBar:SetStatusBarColor(0.14, 0.45, 0.95, 1)
    manaBar:SetMinMaxValues(0, 100)
    manaBar:SetValue(100)
    self.manaBar = manaBar

    -- Life Tap threshold tick mark on Mana Bar
    local manaTick = manaBar:CreateTexture(nil, "OVERLAY")
    manaTick:SetTexture(1, 0.85, 0.2, 0.9)
    manaTick:SetWidth(2)
    manaTick:SetHeight(BAR_HEIGHT - 4)
    self.manaTick = manaTick

    local manaText = manaBar:CreateFontString(nil, "OVERLAY")
    manaText:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    manaText:SetPoint("CENTER", manaBar, "CENTER", 0, 0)
    manaText:SetTextColor(1, 1, 1, 1)
    manaText:SetText("100%")
    self.manaText = manaText

    -- Execute / Phase Indicator Badge
    local execBox = CreateFrame("Frame", "CLC_LOCK_ExecuteBox", f)
    execBox:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, bottomY)
    execBox:SetWidth(execWidth)
    execBox:SetHeight(BAR_HEIGHT)
    execBox:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    execBox:SetBackdropColor(0.10, 0.08, 0.14, 0.95)
    execBox:SetBackdropBorderColor(0.45, 0.35, 0.65, 0.85)

    local execText = execBox:CreateFontString(nil, "OVERLAY")
    execText:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    execText:SetPoint("CENTER", execBox, "CENTER", 0, 0)
    execText:SetText("DEMO")
    execBox.text = execText
    execBox.glow = CreateGlowOverlay(execBox)
    execBox.flashMode = nil
    self.execBox = execBox

    -- Apply saved settings and clear icons to clean standby state
    self:ApplyScale()
    self:ResetPosition(true)
    self:SetLocked(ns.db.locked)
    self:UpdateManaTick()
    self:ClearAllSlots()
    self:UpdateMana()
    self:UpdateExecute()
    self:UpdateVisibility()
end

function UI:ApplyScale()
    if self.frame then
        self.frame:SetScale(ns.db.scale or 1.0)
    end
end

function UI:ResetPosition(useSaved)
    if not self.frame then return end
    local pos = useSaved and ns.db.position or { point = "CENTER", relPoint = "CENTER", x = 0, y = -160 }
    self.frame:ClearAllPoints()
    self.frame:SetPoint(pos.point or "CENTER", UIParent, pos.relPoint or "CENTER", pos.x or 0, pos.y or -160)
end

function UI:SetLocked(locked)
    if not self.frame then return end
    self.frame:EnableMouse(not locked)
    if locked then
        self.dragBar:Hide()
    else
        self.dragBar:Show()
    end
end

function UI:UpdateManaTick()
    if not self.manaBar or not self.manaTick then return end
    local pct = (ns.db.manaThreshold or 25) / 100
    local innerWidth = 236 -- 240 - 4px inset
    self.manaTick:ClearAllPoints()
    self.manaTick:SetPoint("CENTER", self.manaBar, "LEFT", innerWidth * pct, 0)
end

function UI:UpdateMana()
    if not self.manaBar then return end
    local curr = UnitPower("player", 0) or 0
    local max = UnitPowerMax("player", 0) or 1
    if max <= 0 then max = 1 end
    local pct = (curr / max) * 100

    self.manaBar:SetMinMaxValues(0, max)
    self.manaBar:SetValue(curr)
    self.manaText:SetText(format("%d%%  (%d)", floor(pct + 0.5), curr))

    if pct <= (ns.db.manaThreshold or 25) then
        self.manaBar:SetStatusBarColor(0.85, 0.25, 0.35, 1)
    else
        self.manaBar:SetStatusBarColor(0.14, 0.45, 0.95, 1)
    end
end

function UI:UpdateExecute()
    if not self.execBox or ns.testMode then return end

    local spec = ns.spec or "DEMONOLOGY"
    local hasHostile = UnitExists("target") and not UnitIsDead("target") and UnitCanAttack("player", "target")

    if not hasHostile then
        local shortName = (spec == "DEMONOLOGY" and "DEMO") or (spec == "AFFLICTION" and "AFFLI") or "DESTRO"
        self.execBox.text:SetText("|cff9482c9" .. shortName .. "|r")
        self.execBox:SetBackdropColor(0.10, 0.08, 0.14, 0.95)
        self.execBox:SetBackdropBorderColor(0.45, 0.35, 0.65, 0.85)
        self.execBox.flashMode = nil
        self.execBox.glow:Hide()
        return
    end

    local hp = UnitHealth("target") or 0
    local hpMax = UnitHealthMax("target") or 1
    if hpMax <= 0 then hpMax = 1 end
    local pct = (hp / hpMax) * 100

    if spec == "DEMONOLOGY" then
        local burnCut = ns.db.demoBurnCutoff or 20
        if pct < burnCut then
            self.execBox.text:SetText(format("|cffff3333BURN %d%%|r", floor(pct)))
            self.execBox:SetBackdropColor(0.35, 0.05, 0.05, 0.95)
            self.execBox:SetBackdropBorderColor(1.0, 0.25, 0.20, 1)
            self.execBox.flashMode = "URGENT"
        elseif pct <= 35 then
            self.execBox.text:SetText(format("|cffffb326DECIM %d%%|r", floor(pct)))
            self.execBox:SetBackdropColor(0.28, 0.16, 0.04, 0.95)
            self.execBox:SetBackdropBorderColor(1.0, 0.68, 0.15, 1)
            self.execBox.flashMode = "PROC"
        else
            self.execBox.text:SetText(format("|cffccccccDEMO %d%%|r", floor(pct)))
            self.execBox:SetBackdropColor(0.10, 0.08, 0.14, 0.95)
            self.execBox:SetBackdropBorderColor(0.45, 0.35, 0.65, 0.85)
            self.execBox.flashMode = nil
            self.execBox.glow:Hide()
        end
    elseif spec == "AFFLICTION" then
        if pct <= 25 then
            self.execBox.text:SetText(format("|cffff44ffDRAIN %d%%|r", floor(pct)))
            self.execBox:SetBackdropColor(0.32, 0.05, 0.28, 0.95)
            self.execBox:SetBackdropBorderColor(1.0, 0.30, 0.95, 1)
            self.execBox.flashMode = "URGENT"
        elseif pct <= 35 then
            self.execBox.text:SetText(format("|cffc882ff<=35%% (%d%%)|r", floor(pct)))
            self.execBox:SetBackdropColor(0.20, 0.08, 0.30, 0.95)
            self.execBox:SetBackdropBorderColor(0.75, 0.45, 1.0, 1)
            self.execBox.flashMode = "READY"
        else
            self.execBox.text:SetText(format("|cffccccccAFFLI %d%%|r", floor(pct)))
            self.execBox:SetBackdropColor(0.10, 0.08, 0.14, 0.95)
            self.execBox:SetBackdropBorderColor(0.45, 0.35, 0.65, 0.85)
            self.execBox.flashMode = nil
            self.execBox.glow:Hide()
        end
    else -- DESTRUCTION
        if pct <= 35 then
            self.execBox.text:SetText(format("|cffff6633EXEC %d%%|r", floor(pct)))
            self.execBox:SetBackdropColor(0.32, 0.10, 0.04, 0.95)
            self.execBox:SetBackdropBorderColor(1.0, 0.40, 0.15, 1)
            self.execBox.flashMode = "PROC"
        else
            self.execBox.text:SetText(format("|cffccccccDESTRO %d%%|r", floor(pct)))
            self.execBox:SetBackdropColor(0.10, 0.08, 0.14, 0.95)
            self.execBox:SetBackdropBorderColor(0.45, 0.35, 0.65, 0.85)
            self.execBox.flashMode = nil
            self.execBox.glow:Hide()
        end
    end
end

function UI:UpdateVisibility()
    if not self.frame then return end
    if ns.testMode or not ns.db.locked then
        self.frame:Show()
        return
    end

    local vis = ns.db.visibility or "ALWAYS"
    if vis == "ALWAYS" then
        self.frame:Show()
    elseif vis == "COMBAT" then
        if ns.inCombat then self.frame:Show() else self.frame:Hide() end
    elseif vis == "TARGET" then
        if ns.inCombat or (UnitExists("target") and UnitCanAttack("player", "target")) then
            self.frame:Show()
        else
            self.frame:Hide()
        end
    end
end

-- Public API for Stage 3 Rotation Engines
function UI:SetPrioritySlot(slotIdx, iconTexture, flashMode, cdStart, cdDur, subTag)
    local btn = self.priorityButtons[slotIdx]
    if not btn then return end

    if not iconTexture then
        btn.icon:SetTexture(0.08, 0.07, 0.11, 0.7)
        btn.icon:SetDesaturated(false)
        btn.timerText:SetText("")
        btn.stackText:SetText("")
        btn.flashMode = nil
        btn.glow:Hide()
        CooldownFrame_SetTimer(btn.cooldown, 0, 0, 0)
        return
    end

    btn.icon:SetTexture(iconTexture)
    btn.icon:SetDesaturated(false)
    btn.icon:SetAlpha(1)
    btn.stackText:SetText(subTag or "")
    btn.flashMode = flashMode
    if not flashMode then
        btn.glow:Hide()
    end

    if cdStart and cdDur and cdDur > 0 then
        CooldownFrame_SetTimer(btn.cooldown, cdStart, cdDur, 1)
    else
        CooldownFrame_SetTimer(btn.cooldown, 0, 0, 0)
    end
end

-- Public API for Stage 2 Tracker Engine
function UI:SetTrackerSlot(slotIdx, iconTexture, remaining, stacks, isActive, flashMode, cdStart, cdDur)
    local btn = self.trackerButtons[slotIdx]
    if not btn then return end

    if not iconTexture then
        btn.icon:SetTexture(0.08, 0.07, 0.11, 0.5)
        btn.icon:SetDesaturated(false)
        btn.icon:SetAlpha(0.45)
        btn.timerText:SetText("")
        btn.stackText:SetText("")
        btn.flashMode = nil
        btn.glow:Hide()
        CooldownFrame_SetTimer(btn.cooldown, 0, 0, 0)
        return
    end

    btn.icon:SetTexture(iconTexture)
    btn.icon:SetDesaturated(not isActive)
    btn.icon:SetAlpha(isActive and 1.0 or 0.45)

    local tStr = FormatTime(remaining)
    btn.timerText:SetText(tStr)
    if remaining and remaining > 0 and remaining <= 4 then
        btn.timerText:SetTextColor(1, 0.3, 0.25, 1)
    else
        btn.timerText:SetTextColor(1, 1, 1, 1)
    end

    btn.stackText:SetText((stacks and stacks > 0) and tostring(stacks) or "")
    btn.flashMode = flashMode
    if not flashMode then
        btn.glow:Hide()
    end

    if cdStart and cdDur and cdDur > 0 then
        CooldownFrame_SetTimer(btn.cooldown, cdStart, cdDur, 1)
    else
        CooldownFrame_SetTimer(btn.cooldown, 0, 0, 0)
    end
end

function UI:ClearAllSlots()
    for i = 1, 3 do
        self:SetPrioritySlot(i, nil)
    end
    for i = 1, 12 do
        self:SetTrackerSlot(i, nil)
    end
end

-- Smooth pulse driver for all flashing buttons + Execute box
function UI:TickFlash(elapsed)
    self.flashTime = self.flashTime + elapsed

    local function updateGlow(frameObj)
        local mode = frameObj.flashMode
        if mode and FLASH_STYLES[mode] then
            local style = FLASH_STYLES[mode]
            local alpha = 0.45 + 0.55 * (0.5 + 0.5 * sin(self.flashTime * style.speed))
            frameObj.glow:SetGlowColor(style.r, style.g, style.b, alpha)
            frameObj.glow:Show()
        elseif frameObj.glow:IsShown() then
            frameObj.glow:Hide()
        end
    end

    for i = 1, 3 do
        updateGlow(self.priorityButtons[i])
    end
    for i = 1, 12 do
        updateGlow(self.trackerButtons[i])
    end
    if self.execBox then
        updateGlow(self.execBox)
    end
end

function UI:OnSpecChanged()
    if ns.testMode then
        self:SetTestMode(true)
    else
        self:UpdateExecute()
    end
end

-- Stage 1 Preview Mode (/clclock test) using real 3.3.5a Warlock spell icons
function UI:SetTestMode(enabled)
    if not enabled then
        self:ClearAllSlots()
        self:UpdateExecute()
        self:UpdateVisibility()
        return
    end

    self.frame:Show()
    local spec = ns.spec or "DEMONOLOGY"

    if spec == "DEMONOLOGY" then
        self:SetPrioritySlot(1, ns:GetSpellIcon(6353), "READY", 0, 0, "SF")
        self:SetPrioritySlot(2, ns:GetSpellIcon(172), nil, 0, 0, "COR")
        self:SetPrioritySlot(3, ns:GetSpellIcon(686), nil, 0, 0, "SB")

        self:SetTrackerSlot(1, ns:GetSpellIcon(172), 11.4, 0, true, nil)
        self:SetTrackerSlot(2, ns:GetSpellIcon(348), 3.2, 0, true, "URGENT")
        self:SetTrackerSlot(3, ns:GetSpellIcon(603), 42.0, 0, true, nil)
        self:SetTrackerSlot(4, ns:GetSpellIcon(17800), 8.5, 0, true, "URGENT")
        self:SetTrackerSlot(5, nil)
        self:SetTrackerSlot(6, nil)

        self:SetTrackerSlot(7, ns:GetSpellIcon(1454), 28.0, 0, true, nil)
        self:SetTrackerSlot(8, ns:GetSpellIcon(63167), 7.8, 0, true, "PROC")
        self:SetTrackerSlot(9, ns:GetSpellIcon(71165), 12.1, 3, true, "PROC")
        self:SetTrackerSlot(10, ns:GetSpellIcon(47241), 0, 0, true, nil)
        self:SetTrackerSlot(11, ns:GetSpellIcon(54758), 18.0, 0, false, nil)
        self:SetTrackerSlot(12, ns:GetSpellIcon(53909), 0, 4, true, nil)

        self.execBox.text:SetText("|cffffb326DECIM 28%|r")
        self.execBox:SetBackdropColor(0.28, 0.16, 0.04, 0.95)
        self.execBox:SetBackdropBorderColor(1.0, 0.68, 0.15, 1)
        self.execBox.flashMode = "PROC"

    elseif spec == "AFFLICTION" then
        self:SetPrioritySlot(1, ns:GetSpellIcon(48181), "URGENT", 0, 0, "HNT")
        self:SetPrioritySlot(2, ns:GetSpellIcon(1454), nil, 0, 0, "LT")
        self:SetPrioritySlot(3, ns:GetSpellIcon(686), nil, 0, 0, "SB")

        self:SetTrackerSlot(1, ns:GetSpellIcon(48181), 2.8, 0, true, "URGENT")
        self:SetTrackerSlot(2, ns:GetSpellIcon(30108), 9.5, 0, true, nil)
        self:SetTrackerSlot(3, ns:GetSpellIcon(172), 14.2, 0, true, nil)
        self:SetTrackerSlot(4, ns:GetSpellIcon(980), 18.0, 0, true, nil)
        self:SetTrackerSlot(5, ns:GetSpellIcon(32386), 9.0, 3, true, nil)
        self:SetTrackerSlot(6, ns:GetSpellIcon(17800), 9.2, 0, true, "URGENT")

        self:SetTrackerSlot(7, ns:GetSpellIcon(1454), 4.5, 0, true, "READY")
        self:SetTrackerSlot(8, ns:GetSpellIcon(64371), 6.4, 0, true, "PROC")
        self:SetTrackerSlot(9, ns:GetSpellIcon(17941), 8.0, 0, true, "PROC")
        self:SetTrackerSlot(10, ns:GetSpellIcon(53908), 0, 0, true, nil)
        self:SetTrackerSlot(11, ns:GetSpellIcon(54758), 0, 0, true, nil)
        self:SetTrackerSlot(12, ns:GetSpellIcon(53909), 0, 5, true, nil)

        self.execBox.text:SetText("|cffff44ffDRAIN 22%|r")
        self.execBox:SetBackdropColor(0.32, 0.05, 0.28, 0.95)
        self.execBox:SetBackdropBorderColor(1.0, 0.30, 0.95, 1)
        self.execBox.flashMode = "URGENT"

    else -- DESTRUCTION
        self:SetPrioritySlot(1, ns:GetSpellIcon(17962), "READY", 0, 0, "CNF")
        self:SetPrioritySlot(2, ns:GetSpellIcon(50796), nil, 0, 0, "CB")
        self:SetPrioritySlot(3, ns:GetSpellIcon(29722), nil, 0, 0, "INC")

        self:SetTrackerSlot(1, ns:GetSpellIcon(348), 10.6, 0, true, nil)
        self:SetTrackerSlot(2, ns:GetSpellIcon(603), 38.0, 0, true, nil)
        self:SetTrackerSlot(3, ns:GetSpellIcon(172), 0, 0, false, nil)
        self:SetTrackerSlot(4, ns:GetSpellIcon(17800), 19.0, 0, true, nil)
        self:SetTrackerSlot(5, nil)
        self:SetTrackerSlot(6, nil)

        self:SetTrackerSlot(7, ns:GetSpellIcon(1454), 31.0, 0, true, nil)
        self:SetTrackerSlot(8, ns:GetSpellIcon(54277), 11.2, 3, true, "PROC")
        self:SetTrackerSlot(9, ns:GetSpellIcon(17962), 0, 0, true, "READY")
        self:SetTrackerSlot(10, ns:GetSpellIcon(50796), 4.1, 0, false, nil)
        self:SetTrackerSlot(11, ns:GetSpellIcon(54758), 0, 0, true, nil)
        self:SetTrackerSlot(12, ns:GetSpellIcon(53908), 0, 3, true, nil)

        self.execBox.text:SetText("|cffff6633EXEC 30%|r")
        self.execBox:SetBackdropColor(0.32, 0.10, 0.04, 0.95)
        self.execBox:SetBackdropBorderColor(1.0, 0.40, 0.15, 1)
        self.execBox.flashMode = "PROC"
    end
end
