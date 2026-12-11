local _, ns = ...

local FavoritesPanel = ns:RegisterModule("FavoritesPanel")

local DragState = {
    IDLE = "IDLE",
    DRAGGING = "DRAGGING",
}

local MenuState = {
    CLOSED = "CLOSED",
    OPEN = "OPEN",
}

local PANEL_WIDTH = 204
local MIN_PANEL_HEIGHT = 104
local MAX_PANEL_HEIGHT = 516
local HEADER_CHROME_HEIGHT = 38
local BOTTOM_PADDING = 10
local ROW_HEIGHT = 24
local ROW_SPACING = 2
local ROW_STEP = ROW_HEIGHT + ROW_SPACING
local SCROLL_INSET_LEFT = 8
local SCROLL_INSET_RIGHT = 8
local SCROLL_BAR_WIDTH = 10

FavoritesPanel.DragState = DragState
FavoritesPanel.MenuState = MenuState
FavoritesPanel.dragState = DragState.IDLE
FavoritesPanel.menuState = MenuState.CLOSED
FavoritesPanel.frame = nil
FavoritesPanel.scrollFrame = nil
FavoritesPanel.scrollChild = nil
FavoritesPanel.scrollBar = nil
FavoritesPanel.dropIndicator = nil
FavoritesPanel.mouseEventFrame = nil
FavoritesPanel.rows = {}
FavoritesPanel.activeInns = {}
FavoritesPanel.activeMenu = nil
FavoritesPanel.pendingRefresh = false
FavoritesPanel.dragFromIndex = nil
FavoritesPanel.dragTargetIndex = nil

local function HideOwnedTooltip(ownerFrame)
    if not GameTooltip or not GameTooltip:IsShown() then
        return
    end
    local owner = GameTooltip:GetOwner()
    if owner and (owner == ownerFrame or (ownerFrame and owner.IsDescendantOf and owner:IsDescendantOf(ownerFrame))) then
        GameTooltip:Hide()
    end
end

local function ApplyRowIcon(row, innData)
    if not row or not row.Icon then
        return
    end
    if innData and innData.isCity then
        if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(ns.constants.CITY_PIN_ATLAS) then
            row.Icon:SetAtlas(ns.constants.CITY_PIN_ATLAS, false)
            row.Icon:SetTexCoord(0, 1, 0, 1)
        else
            row.Icon:SetTexture(ns.constants.CITY_ICON_FALLBACK)
            row.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
    else
        row.Icon:SetTexture(ns.constants.HEARTHSTONE_TEXTURE)
        row.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end

local function ClosePlayerListIfAnchoredToFavorites()
    if not ns.WindowStateMachine or not FavoritesPanel.scrollChild then
        return
    end
    local anchor = ns.WindowStateMachine.selectedAnchor
    if anchor and anchor.GetParent and anchor:GetParent() == FavoritesPanel.scrollChild then
        ns.WindowStateMachine:ClosePlayerList()
    end
end

function FavoritesPanel:IsContextMenuOpen()
    if self.menuState ~= MenuState.OPEN then
        return false
    end
    if Menu and Menu.GetManager then
        local manager = Menu.GetManager()
        if manager and manager.IsAnyMenuOpen and not manager:IsAnyMenuOpen() then
            self.menuState = MenuState.CLOSED
            self.activeMenu = nil
            return false
        end
    end
    return true
end

function FavoritesPanel:CloseContextMenu()
    if self.menuState == MenuState.CLOSED and not self.activeMenu then
        return
    end
    local menu = self.activeMenu
    self.activeMenu = nil
    self.menuState = MenuState.CLOSED
    if menu then
        if menu.Close then
            menu:Close()
        elseif Menu and Menu.GetManager then
            local manager = Menu.GetManager()
            if manager and manager.CloseMenu then
                manager:CloseMenu(menu)
            elseif manager and manager.GetOpenMenu and manager:GetOpenMenu() == menu and manager.CloseMenus then
                manager:CloseMenus()
            end
        end
    end
    if self.pendingRefresh then
        self.pendingRefresh = false
        self:RefreshRows()
    end
end

function FavoritesPanel:ShowRowTooltip(row)
    if not row or not row.innData then
        return
    end
    if self.dragState ~= DragState.IDLE or self:IsContextMenuOpen() then
        return
    end
    GameTooltip:SetOwner(row, "ANCHOR_LEFT")
    GameTooltip:SetText(row.innData.name, 1, 0.82, 0)
    if row.innData.zoneName and row.innData.zoneName ~= row.innData.name then
        GameTooltip:AddLine(row.innData.zoneName, 0.9, 0.9, 0.9)
    end
    local targetLabel = ns.Database:Get("magesOnly") and "Mages" or "players"
    GameTooltip:AddLine("Left-click to view online " .. targetLabel, 0.2, 1, 0.2)
    GameTooltip:AddLine("Right-click to remove favorite", 0.85, 0.85, 0.85)
    GameTooltip:AddLine("Drag to reorder", 0.65, 0.65, 0.65)
    GameTooltip:Show()
end

function FavoritesPanel:ShowRowContextMenu(row)
    if not row or not row.innData then
        return
    end
    if not MenuUtil or not MenuUtil.CreateContextMenu then
        return
    end

    HideOwnedTooltip(self.frame)
    local innData = row.innData
    local menu = MenuUtil.CreateContextMenu(row, function(_, rootDescription)
        rootDescription:CreateTitle(innData.name)
        rootDescription:CreateButton("Remove favorite", function()
            ClosePlayerListIfAnchoredToFavorites()
            ns.Database:RemoveFavoriteInn(innData.id)
        end)
    end)

    if menu then
        self.activeMenu = menu
        self.menuState = MenuState.OPEN
        if menu.SetClosedCallback then
            menu:SetClosedCallback(function()
                if FavoritesPanel.activeMenu == menu then
                    FavoritesPanel.activeMenu = nil
                    FavoritesPanel.menuState = MenuState.CLOSED
                    if FavoritesPanel.pendingRefresh then
                        FavoritesPanel.pendingRefresh = false
                        FavoritesPanel:RefreshRows()
                    end
                end
            end)
        end
    else
        self.activeMenu = nil
        self.menuState = MenuState.CLOSED
    end
end

function FavoritesPanel:UpdateDragIndicatorFromCursor()
    if self.dragState ~= DragState.DRAGGING or not self.scrollChild or not self.dropIndicator then
        return
    end
    local count = #self.activeInns
    if count == 0 then
        return
    end

    local scale = self.scrollChild:GetEffectiveScale()
    local _, cursorY = GetCursorPosition()
    cursorY = cursorY / scale

    local topY = self.scrollChild:GetTop()
    if not topY then
        return
    end

    local relativeY = topY - cursorY
    local slotIndex = math.floor((relativeY / ROW_STEP) + 0.5) + 1
    if slotIndex < 1 then
        slotIndex = 1
    elseif slotIndex > count then
        slotIndex = count
    end

    self.dragTargetIndex = slotIndex

    local indicatorY = -((slotIndex - 1) * ROW_STEP)
    if slotIndex > self.dragFromIndex then
        indicatorY = -(slotIndex * ROW_STEP) + 1
    end
    self.dropIndicator:ClearAllPoints()
    self.dropIndicator:SetPoint("TOPLEFT", self.scrollChild, "TOPLEFT", 2, indicatorY)
    self.dropIndicator:SetPoint("TOPRIGHT", self.scrollChild, "TOPRIGHT", -2, indicatorY)
    self.dropIndicator:Show()
end

function FavoritesPanel:StartDrag(row)
    if not row or not row.favoriteIndex or #self.activeInns < 2 then
        return
    end
    self:CloseContextMenu()
    HideOwnedTooltip(self.frame)

    self.dragState = DragState.DRAGGING
    self.dragFromIndex = row.favoriteIndex
    self.dragTargetIndex = row.favoriteIndex
    row:SetAlpha(0.45)

    if self.mouseEventFrame then
        self.mouseEventFrame:RegisterEvent("GLOBAL_MOUSE_UP")
    end
    if self.frame then
        self.frame:SetScript("OnUpdate", function()
            FavoritesPanel:UpdateDragIndicatorFromCursor()
        end)
    end
    self:UpdateDragIndicatorFromCursor()
end

function FavoritesPanel:FinishDrag(commitMove)
    if self.dragState ~= DragState.DRAGGING then
        return
    end

    local fromIndex = self.dragFromIndex
    local toIndex = self.dragTargetIndex

    self.dragState = DragState.IDLE
    self.dragFromIndex = nil
    self.dragTargetIndex = nil

    if self.frame then
        self.frame:SetScript("OnUpdate", nil)
    end
    if self.mouseEventFrame then
        self.mouseEventFrame:UnregisterEvent("GLOBAL_MOUSE_UP")
    end
    if self.dropIndicator then
        self.dropIndicator:Hide()
    end
    for _, row in ipairs(self.rows) do
        row:SetAlpha(1)
    end

    if commitMove and fromIndex and toIndex and fromIndex ~= toIndex then
        ClosePlayerListIfAnchoredToFavorites()
        ns.Database:MoveFavoriteInn(fromIndex, toIndex)
    end
end

function FavoritesPanel:GetOrCreateRow(index)
    local existing = self.rows[index]
    if existing then
        return existing
    end

    local row = CreateFrame("Button", nil, self.scrollChild)
    row:SetHeight(ROW_HEIGHT)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:RegisterForDrag("LeftButton")

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    highlight:SetBlendMode("ADD")
    highlight:SetAlpha(0.55)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.Icon = icon

    local iconMask = row:CreateMaskTexture()
    iconMask:SetSize(16, 16)
    iconMask:SetPoint("CENTER", icon, "CENTER", 0, 0)
    iconMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    icon:AddMaskTexture(iconMask)
    row.IconMask = iconMask

    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    nameText:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    row.NameText = nameText

    row:SetScript("OnClick", function(button, mouseButton)
        if FavoritesPanel.dragState ~= DragState.IDLE or not button.innData then
            return
        end
        if mouseButton == "RightButton" then
            FavoritesPanel:ShowRowContextMenu(button)
        elseif mouseButton == "LeftButton" then
            FavoritesPanel:CloseContextMenu()
            HideOwnedTooltip(FavoritesPanel.frame)
            ns.WindowStateMachine:OpenPlayerList(button, button.innData)
            ns.DiscoveryManager:QueryInn(button.innData, false)
        end
    end)

    row:SetScript("OnDragStart", function(button)
        FavoritesPanel:StartDrag(button)
    end)

    row:SetScript("OnDragStop", function()
        FavoritesPanel:FinishDrag(true)
    end)

    row:SetScript("OnEnter", function(button)
        FavoritesPanel:ShowRowTooltip(button)
    end)

    row:SetScript("OnLeave", function(button)
        if GameTooltip:GetOwner() == button then
            GameTooltip:Hide()
        end
    end)

    self.rows[index] = row
    return row
end

function FavoritesPanel:ResolveFavoriteInns()
    local resolved = {}
    local favoriteIDs = ns.Database and ns.Database:GetFavoriteInnIDs() or {}
    for _, innID in ipairs(favoriteIDs) do
        local innData = ns.Inns and ns.Inns:GetInnByID(innID) or nil
        if innData then
            table.insert(resolved, innData)
        end
    end
    return resolved
end

function FavoritesPanel:UpdateScrollBar()
    if not self.scrollFrame or not self.scrollChild or not self.scrollBar then
        return
    end
    local contentHeight = self.scrollChild:GetHeight() or 0
    local viewHeight = self.scrollFrame:GetHeight() or 0
    local maxScroll = math.max(0, contentHeight - viewHeight)
    if maxScroll > 0 then
        self.scrollBar:SetMinMaxValues(0, maxScroll)
        local current = math.min(maxScroll, self.scrollFrame:GetVerticalScroll() or 0)
        self.scrollFrame:SetVerticalScroll(current)
        self.scrollBar:SetValue(current)
        self.scrollBar:Show()
    else
        self.scrollFrame:SetVerticalScroll(0)
        self.scrollBar:SetMinMaxValues(0, 0)
        self.scrollBar:SetValue(0)
        self.scrollBar:Hide()
    end
end

function FavoritesPanel:RefreshRows()
    if not self.frame then
        return
    end
    if self:IsContextMenuOpen() then
        self.pendingRefresh = true
        return
    end

    self:FinishDrag(false)

    local inns = self:ResolveFavoriteInns()
    self.activeInns = inns

    local PanelState = ns.WindowStateMachine.PanelState
    local isPanelEnabled = ns.Database and ns.Database:Get("showFavoritesPanel") == true
    local shouldShow = ns.WindowStateMachine.windowState == PanelState.OPEN and isPanelEnabled and #inns > 0
    if not shouldShow then
        if self.frame:IsShown() then
            ClosePlayerListIfAnchoredToFavorites()
            HideOwnedTooltip(self.frame)
            self.frame:Hide()
        end
        return
    end

    local contentHeight = (#inns * ROW_STEP) + 4
    local desiredHeight = math.max(MIN_PANEL_HEIGHT, math.min(MAX_PANEL_HEIGHT, HEADER_CHROME_HEIGHT + contentHeight + BOTTOM_PADDING))
    self.frame:SetHeight(desiredHeight)

    local needsScroll = (HEADER_CHROME_HEIGHT + contentHeight + BOTTOM_PADDING) > MAX_PANEL_HEIGHT
    local rightInset = needsScroll and -(SCROLL_INSET_RIGHT + SCROLL_BAR_WIDTH + 4) or -SCROLL_INSET_RIGHT
    self.scrollFrame:ClearAllPoints()
    self.scrollFrame:SetPoint("TOPLEFT", self.contentHost, "TOPLEFT", SCROLL_INSET_LEFT, -6)
    self.scrollFrame:SetPoint("BOTTOMRIGHT", self.contentHost, "BOTTOMRIGHT", rightInset, 6)

    local childWidth = math.max(120, PANEL_WIDTH - 14 - SCROLL_INSET_LEFT - (needsScroll and (SCROLL_INSET_RIGHT + SCROLL_BAR_WIDTH + 4) or SCROLL_INSET_RIGHT))
    self.scrollChild:SetWidth(childWidth)
    self.scrollChild:SetHeight(math.max(1, contentHeight))

    for index, innData in ipairs(inns) do
        local row = self:GetOrCreateRow(index)
        row.innData = innData
        row.favoriteIndex = index
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.scrollChild, "TOPLEFT", 0, -((index - 1) * ROW_STEP))
        row:SetPoint("TOPRIGHT", self.scrollChild, "TOPRIGHT", 0, -((index - 1) * ROW_STEP))
        ApplyRowIcon(row, innData)
        row.NameText:SetText(innData.name)
        row:SetAlpha(1)
        row:Show()
    end

    for index = #inns + 1, #self.rows do
        local row = self.rows[index]
        row.innData = nil
        row.favoriteIndex = nil
        row:Hide()
    end

    self.frame:Show()
    self:UpdateScrollBar()
end

function FavoritesPanel:Build(parentFrame)
    if self.frame then
        return self.frame
    end

    local frame = CreateFrame("Frame", "LiminalWebFavoritesPanel", parentFrame, "ButtonFrameTemplate")
    frame:SetSize(PANEL_WIDTH, MIN_PANEL_HEIGHT)
    frame:SetPoint("TOPRIGHT", parentFrame, "TOPLEFT", -4, 0)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:Hide()

    if ButtonFrameTemplate_HidePortrait then
        ButtonFrameTemplate_HidePortrait(frame)
    end
    if ButtonFrameTemplate_HideButtonBar then
        ButtonFrameTemplate_HideButtonBar(frame)
    end
    if ButtonFrameTemplate_HideAttic then
        ButtonFrameTemplate_HideAttic(frame)
    end

    if frame.CloseButton then
        frame.CloseButton:Hide()
    end

    if frame.Inset then
        frame.Inset:ClearAllPoints()
        frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -26)
        frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 6)
    end

    local titleContainer = frame.TitleContainer or frame
    local titleText = (frame.TitleContainer and frame.TitleContainer.TitleText) or frame.TitleText
    if titleText then
        titleText:ClearAllPoints()
        titleText:SetPoint("LEFT", titleContainer, "LEFT", 12, 0)
        titleText:SetJustifyH("LEFT")
        titleText:SetText("Favorites")
    end

    local contentHost = frame.Inset or frame

    local scrollFrame = CreateFrame("ScrollFrame", "LiminalWebFavoritesScrollFrame", contentHost)
    scrollFrame:SetPoint("TOPLEFT", contentHost, "TOPLEFT", SCROLL_INSET_LEFT, -6)
    scrollFrame:SetPoint("BOTTOMRIGHT", contentHost, "BOTTOMRIGHT", -SCROLL_INSET_RIGHT, 6)
    scrollFrame:EnableMouseWheel(true)

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(PANEL_WIDTH - 32, 1)
    scrollFrame:SetScrollChild(scrollChild)

    local scrollBar = CreateFrame("Slider", "LiminalWebFavoritesScrollBar", contentHost, "BackdropTemplate")
    scrollBar:SetOrientation("VERTICAL")
    scrollBar:SetWidth(SCROLL_BAR_WIDTH)
    scrollBar:SetPoint("TOPRIGHT", contentHost, "TOPRIGHT", -6, -8)
    scrollBar:SetPoint("BOTTOMRIGHT", contentHost, "BOTTOMRIGHT", -6, 8)
    scrollBar:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
    })
    scrollBar:SetBackdropColor(0.05, 0.05, 0.05, 0.45)

    local thumbTexture = scrollBar:CreateTexture(nil, "OVERLAY")
    thumbTexture:SetSize(SCROLL_BAR_WIDTH - 2, 34)
    thumbTexture:SetColorTexture(0.68, 0.58, 0.36, 0.85)
    scrollBar:SetThumbTexture(thumbTexture)

    scrollBar:SetScript("OnValueChanged", function(_, value)
        scrollFrame:SetVerticalScroll(value)
    end)
    scrollBar:SetMinMaxValues(0, 0)
    scrollBar:SetValueStep(ROW_STEP)
    scrollBar:SetValue(0)
    scrollBar:Hide()

    scrollFrame:SetScript("OnMouseWheel", function(_, delta)
        local minVal, maxVal = scrollBar:GetMinMaxValues()
        if maxVal <= minVal then
            return
        end
        local nextVal = (scrollFrame:GetVerticalScroll() or 0) - (delta * ROW_STEP)
        if nextVal < minVal then
            nextVal = minVal
        elseif nextVal > maxVal then
            nextVal = maxVal
        end
        scrollBar:SetValue(nextVal)
    end)

    local dropIndicator = scrollChild:CreateTexture(nil, "OVERLAY")
    dropIndicator:SetHeight(2)
    dropIndicator:SetColorTexture(1, 0.82, 0.15, 0.95)
    dropIndicator:Hide()

    local mouseEventFrame = CreateFrame("Frame", nil, frame)
    mouseEventFrame:SetScript("OnEvent", function(_, eventName)
        if eventName == "GLOBAL_MOUSE_UP" and FavoritesPanel.dragState == DragState.DRAGGING then
            FavoritesPanel:FinishDrag(true)
        end
    end)

    frame:SetScript("OnHide", function()
        FavoritesPanel:FinishDrag(false)
        FavoritesPanel:CloseContextMenu()
        HideOwnedTooltip(frame)
    end)

    self.frame = frame
    self.contentHost = contentHost
    self.scrollFrame = scrollFrame
    self.scrollChild = scrollChild
    self.scrollBar = scrollBar
    self.dropIndicator = dropIndicator
    self.mouseEventFrame = mouseEventFrame
    return frame
end

function FavoritesPanel:SyncWithWindowState(windowSnapshot)
    if not self.frame then
        return
    end
    local PanelState = ns.WindowStateMachine.PanelState
    if windowSnapshot.windowState == PanelState.OPEN then
        self:RefreshRows()
    else
        self:FinishDrag(false)
        self:CloseContextMenu()
        HideOwnedTooltip(self.frame)
        self.frame:Hide()
    end
end

function FavoritesPanel:OnInitialize()
    ns.Database:RegisterChangeListener(function(key)
        if key == "favoriteInnIDs" or key == "showFavoritesPanel" or key == "*" then
            FavoritesPanel:RefreshRows()
        end
    end)
end
