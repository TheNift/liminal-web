local _, ns = ...

local PartyTeleportButton = ns:RegisterModule("PartyTeleportButton")

local ButtonMode = {
    HIDDEN = "HIDDEN",
    DIRECT_TELEPORT = "DIRECT_TELEPORT",
    PICKER_TRIGGER = "PICKER_TRIGGER",
}

local PickerState = {
    CLOSED = "CLOSED",
    OPEN = "OPEN",
}

local SCROLL_ICON_FALLBACK = "Interface\\Icons\\INV_Scroll_02"
local DIRECT_BUTTON_WIDTH = 84
local PICKER_BUTTON_WIDTH = 94
local BUTTON_HEIGHT = 19
local BUTTON_GAP = 10
local STATUS_TEXT_SETTINGS_GAP = 12
local PICKER_WIDTH = 204
local PICKER_HEADER_HEIGHT = 28
local PICKER_ROW_HEIGHT = 22
local PICKER_BOTTOM_PADDING = 8
local MAX_PARTY_SLOTS = 4

PartyTeleportButton.ButtonMode = ButtonMode
PartyTeleportButton.PickerState = PickerState
PartyTeleportButton.mode = ButtonMode.HIDDEN
PartyTeleportButton.pickerState = PickerState.CLOSED
PartyTeleportButton.hostFrame = nil
PartyTeleportButton.titleContainer = nil
PartyTeleportButton.statusText = nil
PartyTeleportButton.settingsButton = nil
PartyTeleportButton.directButton = nil
PartyTeleportButton.pickerTriggerButton = nil
PartyTeleportButton.pickerFrame = nil
PartyTeleportButton.dismissEventFrame = nil
PartyTeleportButton.pickerRows = {}
PartyTeleportButton.attributesInitialized = false
PartyTeleportButton.pendingCombatRefresh = false
PartyTeleportButton.currentMembers = {}

local function GetScrollCount()
    if C_Item and C_Item.GetItemCount then
        return C_Item.GetItemCount(ns.constants.SCROLL_ITEM_ID, false, false, false) or 0
    elseif GetItemCount then
        return GetItemCount(ns.constants.SCROLL_ITEM_ID) or 0
    end
    return 0
end

local function GetScrollIconTexture()
    if C_Item and C_Item.GetItemIconByID then
        local icon = C_Item.GetItemIconByID(ns.constants.SCROLL_ITEM_ID)
        if icon then
            return icon
        end
    elseif GetItemIcon then
        local icon = GetItemIcon(ns.constants.SCROLL_ITEM_ID)
        if icon then
            return icon
        end
    end
    return SCROLL_ICON_FALLBACK
end

local function FormatClassColoredText(name, classFilename)
    if classFilename and C_ClassColor and C_ClassColor.GetClassColor then
        local color = C_ClassColor.GetClassColor(classFilename)
        if color then
            return color:WrapTextInColorCode(name)
        end
    end
    return name
end

local function CollectPartyMembers()
    if IsInRaid and IsInRaid() then
        return {}
    end
    local subgroupCount = GetNumSubgroupMembers and GetNumSubgroupMembers() or 0
    if subgroupCount <= 0 then
        return {}
    end

    local members = {}
    for slotIndex = 1, MAX_PARTY_SLOTS do
        local unitToken = "party" .. tostring(slotIndex)
        if UnitExists and UnitExists(unitToken) then
            local rawName, rawRealm = nil, nil
            if UnitName then
                rawName, rawRealm = UnitName(unitToken)
            end
            local safeName = ns.SecretGuards:SafeString(rawName)
            local safeRealm = ns.SecretGuards:SafeString(rawRealm)
            local displayName = (safeName and safeName ~= "") and safeName or ("Party " .. tostring(slotIndex))
            local fullName = displayName
            if safeName and safeName ~= "" and safeRealm and safeRealm ~= "" then
                fullName = safeName .. "-" .. safeRealm
            end
            local _, rawClass = UnitClass(unitToken)
            local classFilename = ns.SecretGuards:SafeString(rawClass)
            local isConnected = (not UnitIsConnected) or (UnitIsConnected(unitToken) == true)
            local restingRecord = (safeName and ns.RestingBeacon) and ns.RestingBeacon:GetPeerStatus(fullName) or nil
            local isResting = restingRecord ~= nil and restingRecord.isResting == true

            table.insert(members, {
                unit = unitToken,
                slotIndex = slotIndex,
                name = displayName,
                fullName = fullName,
                classFilename = classFilename,
                isConnected = isConnected,
                isResting = isResting,
                restingSubzone = restingRecord and restingRecord.subzone or "",
            })
        end
    end
    return members
end

local function ProbePartyMembersIfIdle(members)
    if not ns.RestingBeacon or not members or #members == 0 then
        return
    end
    if ns.RestingBeacon.probeState ~= ns.RestingBeacon.ProbeState.IDLE then
        return
    end
    local targets = {}
    for _, member in ipairs(members) do
        if member.isConnected and member.fullName then
            table.insert(targets, { name = member.fullName })
        end
    end
    if #targets > 0 then
        ns.RestingBeacon:ProbePlayers(targets, false)
    end
end

local function PopulateTeleportTooltip(anchorFrame, memberEntry)
    GameTooltip:SetOwner(anchorFrame, "ANCHOR_BOTTOMRIGHT")
    if memberEntry then
        GameTooltip:SetText("Teleport to " .. FormatClassColoredText(memberEntry.name, memberEntry.classFilename), 1, 0.82, 0)
        if not memberEntry.isConnected then
            GameTooltip:AddLine("Player is offline.", 0.75, 0.4, 0.4)
        elseif memberEntry.isResting then
            local subzone = memberEntry.restingSubzone or ""
            if subzone ~= "" then
                GameTooltip:AddLine("Resting (" .. subzone .. ")", 0.2, 1, 0.35)
            else
                GameTooltip:AddLine("Resting", 0.2, 1, 0.35)
            end
        end
        if IsResting and not IsResting() then
            GameTooltip:AddLine("You must be resting at an inn or city.", 1, 0.45, 0.3)
        else
            GameTooltip:AddLine("Click to use Scroll of Liminal Passage.", 0.2, 1, 0.2)
        end
    else
        GameTooltip:SetText("Teleport to Party Member", 1, 0.82, 0)
        if IsResting and not IsResting() then
            GameTooltip:AddLine("You must be resting at an inn or city.", 1, 0.45, 0.3)
        end
        GameTooltip:AddLine("Click to choose a party member.", 0.2, 1, 0.2)
    end
    GameTooltip:Show()
end

local function StyleTopBarButton(button, width, showDropdownArrow)
    button:SetSize(width, BUTTON_HEIGHT)
    button:SetText("Teleport")

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(13, 13)
    icon:SetPoint("LEFT", button, "LEFT", 6, 0)
    icon:SetTexture(GetScrollIconTexture())
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button.ScrollIcon = icon

    local fontString = button:GetFontString()
    if fontString then
        fontString:SetFontObject("GameFontNormalSmall")
        fontString:ClearAllPoints()
        fontString:SetPoint("LEFT", icon, "RIGHT", 4, 0)
        if showDropdownArrow then
            fontString:SetPoint("RIGHT", button, "RIGHT", -16, 0)
        else
            fontString:SetPoint("RIGHT", button, "RIGHT", -6, 0)
        end
        fontString:SetJustifyH("CENTER")
    end

    if showDropdownArrow then
        local arrow = button:CreateTexture(nil, "ARTWORK")
        arrow:SetSize(10, 10)
        arrow:SetPoint("RIGHT", button, "RIGHT", -5, -1)
        arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
        button.DropdownArrow = arrow
    end
end

function PartyTeleportButton:EnsureSecureAttributes()
    if self.attributesInitialized then
        return true
    end
    if InCombatLockdown and InCombatLockdown() then
        self.pendingCombatRefresh = true
        return false
    end

    if self.directButton then
        self.directButton:RegisterForClicks("LeftButtonUp")
        self.directButton:SetAttribute("useOnKeyDown", false)
        self.directButton:SetAttribute("type", "macro")
        self.directButton:SetAttribute("macrotext", string.format("/use [@party1,exists] item:%d", ns.constants.SCROLL_ITEM_ID))
    end

    for slotIndex = 1, MAX_PARTY_SLOTS do
        local row = self.pickerRows[slotIndex]
        if row then
            row:RegisterForClicks("LeftButtonUp")
            row:SetAttribute("useOnKeyDown", false)
            row:SetAttribute("type", "macro")
            row:SetAttribute("macrotext", string.format("/use [@party%d,exists] item:%d", slotIndex, ns.constants.SCROLL_ITEM_ID))
        end
    end

    self.attributesInitialized = true
    return true
end

function PartyTeleportButton:UpdateButtonAnchors()
    if not self.directButton or not self.pickerTriggerButton or not self.settingsButton then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        self.pendingCombatRefresh = true
        return
    end

    local offsetX = -BUTTON_GAP
    if self.statusText and self.statusText:IsShown() then
        local rawWidth = (self.statusText.GetStringWidth and self.statusText:GetStringWidth()) or self.statusText:GetWidth() or 0
        local statusWidth = math.ceil(rawWidth)
        if statusWidth > 0 then
            offsetX = -(statusWidth + STATUS_TEXT_SETTINGS_GAP + BUTTON_GAP)
        end
    end

    self.directButton:ClearAllPoints()
    self.directButton:SetPoint("RIGHT", self.settingsButton, "LEFT", offsetX, 0)

    self.pickerTriggerButton:ClearAllPoints()
    self.pickerTriggerButton:SetPoint("RIGHT", self.settingsButton, "LEFT", offsetX, 0)
end

function PartyTeleportButton:ClosePicker()
    if self.pickerState == PickerState.CLOSED then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        self.pendingCombatRefresh = true
        return
    end
    self.pickerState = PickerState.CLOSED
    if self.pickerFrame then
        self.pickerFrame:Hide()
    end
    if self.dismissEventFrame then
        self.dismissEventFrame:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    end
end

function PartyTeleportButton:RefreshPickerRows()
    if not self.pickerFrame then
        return
    end
    local canModifySecure = not (InCombatLockdown and InCombatLockdown())
    local membersBySlot = {}
    for _, member in ipairs(self.currentMembers) do
        membersBySlot[member.slotIndex] = member
    end

    local visibleIndex = 0
    for slotIndex = 1, MAX_PARTY_SLOTS do
        local row = self.pickerRows[slotIndex]
        local member = membersBySlot[slotIndex]
        if row then
            row.memberEntry = member
            if member then
                visibleIndex = visibleIndex + 1
                row.NameText:SetText(FormatClassColoredText(member.name, member.classFilename))
                if not member.isConnected then
                    row.StatusText:SetText("Offline")
                    row.StatusText:SetTextColor(0.55, 0.55, 0.55)
                elseif member.isResting then
                    row.StatusText:SetText("Resting")
                    row.StatusText:SetTextColor(0.2, 1, 0.35)
                else
                    row.StatusText:SetText("")
                end
                if canModifySecure then
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", self.pickerFrame, "TOPLEFT", 10, -(PICKER_HEADER_HEIGHT + (visibleIndex - 1) * PICKER_ROW_HEIGHT))
                    row:SetPoint("TOPRIGHT", self.pickerFrame, "TOPRIGHT", -10, -(PICKER_HEADER_HEIGHT + (visibleIndex - 1) * PICKER_ROW_HEIGHT))
                    row:Show()
                end
            elseif canModifySecure then
                row:Hide()
            end
        end
    end

    if canModifySecure then
        local totalHeight = PICKER_HEADER_HEIGHT + math.max(1, visibleIndex) * PICKER_ROW_HEIGHT + PICKER_BOTTOM_PADDING
        self.pickerFrame:SetHeight(totalHeight)
    else
        self.pendingCombatRefresh = true
    end
end

function PartyTeleportButton:OpenPicker()
    if self.mode ~= ButtonMode.PICKER_TRIGGER or not self.pickerFrame then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        self.pendingCombatRefresh = true
        return
    end
    if not self:EnsureSecureAttributes() then
        return
    end

    self.currentMembers = CollectPartyMembers()
    self:RefreshPickerRows()
    self.pickerState = PickerState.OPEN
    self.pickerFrame:ClearAllPoints()
    self.pickerFrame:SetPoint("TOPRIGHT", self.pickerTriggerButton, "BOTTOMRIGHT", 0, -4)
    self.pickerFrame:Show()
    if self.dismissEventFrame then
        self.dismissEventFrame:RegisterEvent("GLOBAL_MOUSE_DOWN")
    end
    ProbePartyMembersIfIdle(self.currentMembers)
end

function PartyTeleportButton:TogglePicker()
    if self.pickerState == PickerState.OPEN then
        self:ClosePicker()
    else
        self:OpenPicker()
    end
end

function PartyTeleportButton:UpdateState()
    if not self.directButton or not self.pickerTriggerButton then
        return
    end

    local scrollCount = GetScrollCount()
    local members = CollectPartyMembers()
    self.currentMembers = members

    local nextMode = ButtonMode.HIDDEN
    if scrollCount > 0 and #members == 1 then
        nextMode = ButtonMode.DIRECT_TELEPORT
    elseif scrollCount > 0 and #members >= 2 then
        nextMode = ButtonMode.PICKER_TRIGGER
    end

    local iconTexture = GetScrollIconTexture()
    if self.directButton.ScrollIcon then
        self.directButton.ScrollIcon:SetTexture(iconTexture)
    end
    if self.pickerTriggerButton.ScrollIcon then
        self.pickerTriggerButton.ScrollIcon:SetTexture(iconTexture)
    end

    if InCombatLockdown and InCombatLockdown() then
        self.pendingCombatRefresh = true
        if self.pickerState == PickerState.OPEN then
            self:RefreshPickerRows()
        end
        return
    end

    self.mode = nextMode
    self:EnsureSecureAttributes()
    self:UpdateButtonAnchors()

    if nextMode == ButtonMode.DIRECT_TELEPORT then
        self:ClosePicker()
        local soleMember = members[1]
        if soleMember and soleMember.unit then
            self.directButton:SetAttribute("macrotext", string.format("/use [@%s,exists] item:%d", soleMember.unit, ns.constants.SCROLL_ITEM_ID))
        end
        self.pickerTriggerButton:Hide()
        self.directButton:Show()
        ProbePartyMembersIfIdle(members)
    elseif nextMode == ButtonMode.PICKER_TRIGGER then
        self.directButton:Hide()
        self.pickerTriggerButton:Show()
        if self.pickerState == PickerState.OPEN then
            self:RefreshPickerRows()
        end
    else
        self:ClosePicker()
        self.directButton:Hide()
        self.pickerTriggerButton:Hide()
    end
end

function PartyTeleportButton:Build(parentFrame, titleContainer, statusText, settingsButton)
    if self.directButton then
        return
    end

    self.hostFrame = parentFrame
    self.titleContainer = titleContainer
    self.statusText = statusText
    self.settingsButton = settingsButton

    local buttonFrameLevel = titleContainer:GetFrameLevel() + 1
    if parentFrame.CloseButton then
        buttonFrameLevel = math.max(titleContainer:GetFrameLevel(), parentFrame.CloseButton:GetFrameLevel()) + 1
    end

    local directButton = CreateFrame("Button", "LiminalWebDirectTeleportButton", titleContainer, "SecureActionButtonTemplate, UIPanelButtonTemplate")
    directButton:SetFrameLevel(buttonFrameLevel)
    StyleTopBarButton(directButton, DIRECT_BUTTON_WIDTH, false)
    directButton:Hide()
    directButton:SetScript("OnEnter", function(button)
        PopulateTeleportTooltip(button, PartyTeleportButton.currentMembers[1])
    end)
    directButton:SetScript("OnLeave", function(button)
        if GameTooltip:GetOwner() == button then
            GameTooltip:Hide()
        end
    end)

    local pickerTriggerButton = CreateFrame("Button", "LiminalWebPartyTeleportButton", titleContainer, "UIPanelButtonTemplate")
    pickerTriggerButton:SetFrameLevel(buttonFrameLevel)
    StyleTopBarButton(pickerTriggerButton, PICKER_BUTTON_WIDTH, true)
    pickerTriggerButton:Hide()
    pickerTriggerButton:SetScript("OnClick", function()
        PartyTeleportButton:TogglePicker()
    end)
    pickerTriggerButton:SetScript("OnEnter", function(button)
        if PartyTeleportButton.pickerState ~= PickerState.OPEN then
            PopulateTeleportTooltip(button, nil)
        end
    end)
    pickerTriggerButton:SetScript("OnLeave", function(button)
        if GameTooltip:GetOwner() == button then
            GameTooltip:Hide()
        end
    end)

    local pickerFrame = CreateFrame("Frame", "LiminalWebPartyTeleportPicker", parentFrame, "BackdropTemplate")
    pickerFrame:SetWidth(PICKER_WIDTH)
    pickerFrame:SetHeight(PICKER_HEADER_HEIGHT + PICKER_ROW_HEIGHT + PICKER_BOTTOM_PADDING)
    pickerFrame:SetFrameStrata("DIALOG")
    pickerFrame:SetFrameLevel(parentFrame:GetFrameLevel() + 50)
    pickerFrame:EnableMouse(true)
    pickerFrame:SetClampedToScreen(true)
    pickerFrame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 20,
        insets = { left = 5, right = 5, top = 5, bottom = 5 },
    })
    pickerFrame:Hide()

    local headerText = pickerFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    headerText:SetPoint("TOPLEFT", pickerFrame, "TOPLEFT", 12, -9)
    headerText:SetPoint("TOPRIGHT", pickerFrame, "TOPRIGHT", -12, -9)
    headerText:SetJustifyH("LEFT")
    headerText:SetText("Teleport to Party Member")

    local divider = pickerFrame:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(0.45, 0.40, 0.30, 0.6)
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", pickerFrame, "TOPLEFT", 9, -24)
    divider:SetPoint("TOPRIGHT", pickerFrame, "TOPRIGHT", -9, -24)

    for slotIndex = 1, MAX_PARTY_SLOTS do
        local row = CreateFrame("Button", "LiminalWebPartyTeleportRow" .. tostring(slotIndex), pickerFrame, "SecureActionButtonTemplate")
        row:SetHeight(PICKER_ROW_HEIGHT)
        row:Hide()

        local highlight = row:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        highlight:SetBlendMode("ADD")
        highlight:SetAlpha(0.55)

        local statusLabel = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        statusLabel:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        statusLabel:SetJustifyH("RIGHT")
        row.StatusText = statusLabel

        local nameLabel = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        nameLabel:SetPoint("LEFT", row, "LEFT", 6, 0)
        nameLabel:SetPoint("RIGHT", statusLabel, "LEFT", -6, 0)
        nameLabel:SetJustifyH("LEFT")
        nameLabel:SetWordWrap(false)
        row.NameText = nameLabel

        row:HookScript("PostClick", function()
            PartyTeleportButton:ClosePicker()
        end)

        row:SetScript("OnEnter", function(button)
            if button.memberEntry then
                PopulateTeleportTooltip(button, button.memberEntry)
            end
        end)

        row:SetScript("OnLeave", function(button)
            if GameTooltip:GetOwner() == button then
                GameTooltip:Hide()
            end
        end)

        self.pickerRows[slotIndex] = row
    end

    local dismissEventFrame = CreateFrame("Frame", nil, pickerFrame)
    dismissEventFrame:SetScript("OnEvent", function(_, eventName)
        if eventName == "GLOBAL_MOUSE_DOWN" and PartyTeleportButton.pickerState == PickerState.OPEN then
            local overPicker = pickerFrame:IsMouseOver()
            local overTrigger = pickerTriggerButton:IsMouseOver()
            if not overPicker and not overTrigger then
                PartyTeleportButton:ClosePicker()
            end
        end
    end)

    self.directButton = directButton
    self.pickerTriggerButton = pickerTriggerButton
    self.pickerFrame = pickerFrame
    self.dismissEventFrame = dismissEventFrame

    self:EnsureSecureAttributes()
    self:UpdateState()
end

function PartyTeleportButton:OnWindowStateChanged(snapshot)
    local PanelState = ns.WindowStateMachine.PanelState
    if snapshot.windowState ~= PanelState.OPEN then
        self:ClosePicker()
    else
        self:UpdateState()
    end
end

function PartyTeleportButton:OnInitialize()
    ns.WindowStateMachine:Subscribe(function(snapshot)
        PartyTeleportButton:OnWindowStateChanged(snapshot)
    end)

    local function RefreshIfVisible()
        if PartyTeleportButton.hostFrame and PartyTeleportButton.hostFrame:IsShown() then
            PartyTeleportButton:UpdateState()
        end
    end

    ns.Events:RegisterEvent("GROUP_ROSTER_UPDATE", RefreshIfVisible)
    ns.Events:RegisterEvent("UNIT_CONNECTION", RefreshIfVisible)
    ns.Events:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        if PartyTeleportButton.pendingCombatRefresh then
            PartyTeleportButton.pendingCombatRefresh = false
            PartyTeleportButton:UpdateState()
        end
    end)

    if ns.RestingBeacon then
        ns.RestingBeacon:Subscribe(function()
            if PartyTeleportButton.hostFrame and PartyTeleportButton.hostFrame:IsShown() then
                PartyTeleportButton.currentMembers = CollectPartyMembers()
                if PartyTeleportButton.pickerState == PickerState.OPEN then
                    PartyTeleportButton:RefreshPickerRows()
                end
            end
        end)
    end
end
