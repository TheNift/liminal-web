local _, ns = ...

local QuickTeleportPrompt = ns:RegisterModule("QuickTeleportPrompt")

local PromptState = {
    HIDDEN = "HIDDEN",
    SHOWN = "SHOWN",
}

local FRAME_WIDTH = 248
local FRAME_HEIGHT = 80
local SCROLL_ICON_FALLBACK = "Interface\\Icons\\INV_Scroll_02"

QuickTeleportPrompt.PromptState = PromptState
QuickTeleportPrompt.state = PromptState.HIDDEN
QuickTeleportPrompt.frame = nil
QuickTeleportPrompt.teleportButton = nil
QuickTeleportPrompt.statusText = nil
QuickTeleportPrompt.currentMember = nil
QuickTeleportPrompt.dismissedMemberKey = nil
QuickTeleportPrompt.pendingCombatRefresh = false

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

local function FormatClassColoredName(name, classFilename)
    if classFilename and C_ClassColor and C_ClassColor.GetClassColor then
        local color = C_ClassColor.GetClassColor(classFilename)
        if color then
            return color:WrapTextInColorCode(name)
        end
    end
    return name or ""
end

local function BuildMemberKey(member)
    if not member or not member.fullName then
        return nil
    end
    local contactStamp = member.contact and member.contact.timestamp or 0
    return ns:NormalizePlayerName(member.fullName) .. ":" .. tostring(math.floor(contactStamp))
end

local function IsLocalResting()
    if ns.RestingBeacon and ns.RestingBeacon.IsLocalPlayerResting then
        return ns.RestingBeacon:IsLocalPlayerResting()
    end
    return IsResting and IsResting() == true or false
end

function QuickTeleportPrompt:RestorePosition()
    if not self.frame then
        return
    end
    local pos = ns.Database:Get("quickTeleportPosition")
    self.frame:ClearAllPoints()
    if type(pos) == "table" and pos.point and pos.relativePoint and pos.x and pos.y then
        self.frame:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
    else
        self.frame:SetPoint("TOP", UIParent, "TOP", 0, -140)
    end
end

function QuickTeleportPrompt:SavePosition()
    if not self.frame then
        return
    end
    local point, _, relativePoint, x, y = self.frame:GetPoint(1)
    if point and relativePoint then
        ns.Database:Set("quickTeleportPosition", {
            point = point,
            relativePoint = relativePoint,
            x = x,
            y = y,
        })
    end
end

function QuickTeleportPrompt:UpdateButtonAppearance(member)
    if not self.frame or not self.teleportButton or not member then
        return
    end
    if self.teleportButton.ScrollIcon then
        self.teleportButton.ScrollIcon:SetTexture(GetScrollIconTexture())
    end
    local coloredName = FormatClassColoredName(member.name, member.classFilename)
    self.teleportButton:SetText("Teleport to " .. coloredName)

    if not self.statusText then
        return
    end
    if not member.isConnected then
        self.statusText:SetText("Party member is offline.")
        self.statusText:SetTextColor(0.85, 0.45, 0.45)
    elseif not IsLocalResting() then
        self.statusText:SetText("Rest at an inn or city to teleport.")
        self.statusText:SetTextColor(1, 0.45, 0.35)
    elseif member.isResting and member.restingSubzone and member.restingSubzone ~= "" then
        self.statusText:SetText("Resting in " .. member.restingSubzone)
        self.statusText:SetTextColor(0.2, 1, 0.35)
    elseif member.contact and member.contact.innData and member.contact.innData.name then
        self.statusText:SetText("Destination: " .. member.contact.innData.name)
        self.statusText:SetTextColor(0.8, 0.9, 0.8)
    else
        self.statusText:SetText("Click to use Scroll of Liminal Passage.")
        self.statusText:SetTextColor(0.8, 0.8, 0.8)
    end
end

function QuickTeleportPrompt:Build()
    if self.frame then
        return self.frame
    end

    local frame = CreateFrame("Frame", "LiminalWebQuickTeleportPrompt", UIParent, "BackdropTemplate")
    frame:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 20,
        insets = { left = 5, right = 5, top = 5, bottom = 5 },
    })
    frame:Hide()

    frame:SetScript("OnDragStart", function(self)
        if InCombatLockdown and InCombatLockdown() then
            return
        end
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        if InCombatLockdown and InCombatLockdown() then
            return
        end
        self:StopMovingOrSizing()
        QuickTeleportPrompt:SavePosition()
    end)

    local titleText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    titleText:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -9)
    titleText:SetText("Liminal Web")

    local closeButton = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    closeButton:SetSize(20, 20)
    closeButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)
    closeButton:SetScript("OnClick", function()
        QuickTeleportPrompt:DismissForCurrentMember()
    end)

    local teleportButton = CreateFrame("Button", "LiminalWebQuickTeleportSecureButton", frame, "SecureActionButtonTemplate, UIPanelButtonTemplate")
    teleportButton:SetSize(FRAME_WIDTH - 24, 24)
    teleportButton:SetPoint("TOP", frame, "TOP", 0, -28)
    teleportButton:RegisterForClicks("LeftButtonUp")
    teleportButton:SetAttribute("useOnKeyDown", false)
    teleportButton:SetAttribute("type", "macro")

    local icon = teleportButton:CreateTexture(nil, "ARTWORK")
    icon:SetSize(14, 14)
    icon:SetPoint("LEFT", teleportButton, "LEFT", 8, 0)
    icon:SetTexture(GetScrollIconTexture())
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    teleportButton.ScrollIcon = icon

    local fontString = teleportButton:GetFontString()
    if fontString then
        fontString:SetFontObject("GameFontNormalSmall")
        fontString:ClearAllPoints()
        fontString:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        fontString:SetPoint("RIGHT", teleportButton, "RIGHT", -8, 0)
        fontString:SetJustifyH("CENTER")
        fontString:SetWordWrap(false)
    end

    teleportButton:SetScript("OnEnter", function(button)
        local member = QuickTeleportPrompt.currentMember
        if not member then
            return
        end
        GameTooltip:SetOwner(button, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Teleport to " .. FormatClassColoredName(member.name, member.classFilename), 1, 0.82, 0)
        if not IsLocalResting() then
            GameTooltip:AddLine("You must be resting at an inn or city.", 1, 0.45, 0.3)
        else
            GameTooltip:AddLine("Click to use Scroll of Liminal Passage.", 0.2, 1, 0.2)
        end
        GameTooltip:Show()
    end)

    teleportButton:SetScript("OnLeave", function(button)
        if GameTooltip:GetOwner() == button then
            GameTooltip:Hide()
        end
    end)

    local statusText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("TOPLEFT", teleportButton, "BOTTOMLEFT", 0, -5)
    statusText:SetPoint("TOPRIGHT", teleportButton, "BOTTOMRIGHT", 0, -5)
    statusText:SetJustifyH("CENTER")
    statusText:SetWordWrap(false)

    self.frame = frame
    self.teleportButton = teleportButton
    self.statusText = statusText
    self:RestorePosition()
    return frame
end

function QuickTeleportPrompt:DismissForCurrentMember()
    if self.currentMember then
        self.dismissedMemberKey = BuildMemberKey(self.currentMember)
    end
    if InCombatLockdown and InCombatLockdown() then
        self.pendingCombatRefresh = true
        return
    end
    self.state = PromptState.HIDDEN
    if self.frame then
        self.frame:Hide()
    end
end

function QuickTeleportPrompt:Evaluate()
    local PanelState = ns.WindowStateMachine.PanelState
    local isMainWindowClosed = ns.WindowStateMachine.windowState == PanelState.CLOSED
    local arrangedMember = isMainWindowClosed and ns.TravelTracker and ns.TravelTracker:FindArrangedPartyMember() or nil
    local scrollCount = arrangedMember and GetScrollCount() or 0
    local memberKey = BuildMemberKey(arrangedMember)

    if not arrangedMember then
        self.dismissedMemberKey = nil
    end

    local shouldShow = isMainWindowClosed
        and arrangedMember ~= nil
        and scrollCount > 0
        and memberKey ~= self.dismissedMemberKey

    self.currentMember = arrangedMember

    if InCombatLockdown and InCombatLockdown() then
        self.pendingCombatRefresh = true
        if self.state == PromptState.SHOWN and arrangedMember then
            self:UpdateButtonAppearance(arrangedMember)
        end
        return
    end

    if shouldShow then
        if not self.frame then
            self:Build()
        end
        self.teleportButton:SetAttribute("macrotext", string.format("/use [@%s,exists] item:%d", arrangedMember.unit, ns.constants.SCROLL_ITEM_ID))
        self:UpdateButtonAppearance(arrangedMember)
        self.state = PromptState.SHOWN
        self.frame:Show()
        if ns.RestingBeacon and ns.RestingBeacon.probeState == ns.RestingBeacon.ProbeState.IDLE and arrangedMember.isConnected then
            ns.RestingBeacon:ProbePlayers({ { name = arrangedMember.fullName } }, false)
        end
    else
        self.state = PromptState.HIDDEN
        if self.frame and self.frame:IsShown() then
            if GameTooltip:GetOwner() == self.teleportButton then
                GameTooltip:Hide()
            end
            self.frame:Hide()
        end
    end
end

function QuickTeleportPrompt:OnInitialize()
    ns.WindowStateMachine:Subscribe(function()
        QuickTeleportPrompt:Evaluate()
    end)

    if ns.TravelTracker then
        ns.TravelTracker:SubscribeArrangedStateChanged(function()
            QuickTeleportPrompt:Evaluate()
        end)
    end

    ns.Events:RegisterEvent("BAG_UPDATE_DELAYED", function()
        QuickTeleportPrompt:Evaluate()
    end)

    ns.Events:RegisterEvent("UNIT_CONNECTION", function()
        QuickTeleportPrompt:Evaluate()
    end)

    ns.Events:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        if QuickTeleportPrompt.pendingCombatRefresh then
            QuickTeleportPrompt.pendingCombatRefresh = false
            QuickTeleportPrompt:Evaluate()
        end
    end)

    if ns.RestingBeacon then
        ns.RestingBeacon:Subscribe(function()
            if QuickTeleportPrompt.state == PromptState.SHOWN then
                QuickTeleportPrompt:Evaluate()
            end
        end)
    end
end
