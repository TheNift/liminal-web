local _, ns = ...

local PlayerList = ns:RegisterModule("PlayerList")

local TooltipState = {
    ENABLED = "ENABLED",
    SUPPRESSED_BY_CLICK = "SUPPRESSED_BY_CLICK",
    SUPPRESSED_BY_MENU = "SUPPRESSED_BY_MENU",
}

local RowKind = {
    HEADER = "HEADER",
    PLAYER = "PLAYER",
}

local SectionKind = {
    RESTING = "RESTING",
    CITY = "CITY",
    AREA = "AREA",
}

local SECTION_HEADER_COLORS = {
    [SectionKind.RESTING] = { 0.2, 1, 0.35 },
    [SectionKind.CITY] = { 1, 0.82, 0 },
    [SectionKind.AREA] = { 0.82, 0.78, 0.65 },
}

local POPUP_WIDTH = 248
local POPUP_HEIGHT = 276
local ROW_HEIGHT = 22
local HEADER_ROW_HEIGHT = 18
local HEADER_ROW_HEIGHT_SPACED = 22
local ROW_HIGHLIGHT_ALPHA = 0.55
local MARGIN = 8

PlayerList.TooltipState = TooltipState
PlayerList.RowKind = RowKind
PlayerList.SectionKind = SectionKind
PlayerList.tooltipState = TooltipState.ENABLED
PlayerList.frame = nil
PlayerList.mouseEventFrame = nil
PlayerList.scrollBox = nil
PlayerList.scrollBar = nil
PlayerList.scrollView = nil
PlayerList.currentInn = nil
PlayerList.lastRenderedInnID = nil
PlayerList.pendingSnapshot = nil
PlayerList.cooldownTicker = nil
PlayerList.hoveredRow = nil
PlayerList.restoreScheduled = false

local function StopCooldownTicker()
    if PlayerList.cooldownTicker then
        PlayerList.cooldownTicker:Cancel()
        PlayerList.cooldownTicker = nil
    end
end

local function IsAnyMouseButtonPressed()
    if IsMouseButtonDown then
        return IsMouseButtonDown() == true
    end
    return false
end

local function HideOwnedTooltip()
    if GameTooltip and GameTooltip:IsShown() then
        local owner = GameTooltip:GetOwner()
        if owner and (owner == PlayerList.hoveredRow or owner:GetParent() == PlayerList.scrollBox or (PlayerList.scrollBox and owner.IsDescendantOf and owner:IsDescendantOf(PlayerList.scrollBox))) then
            GameTooltip:Hide()
        end
    end
end

local function FormatClassColoredName(playerEntry)
    local label = playerEntry.displayName or playerEntry.name or ""
    if playerEntry.classFilename and C_ClassColor and C_ClassColor.GetClassColor then
        local color = C_ClassColor.GetClassColor(playerEntry.classFilename)
        if color then
            return color:WrapTextInColorCode(label)
        end
    end
    return label
end

local function FormatPlayerCount(count, isCapped)
    local maxResults = ns.constants.MAX_WHO_RESULTS
    if count > maxResults then
        return tostring(count)
    end
    if count == maxResults or (isCapped and count >= maxResults - 1) then
        return tostring(maxResults) .. "+"
    end
    return tostring(count)
end

local function TrimString(value)
    if type(value) ~= "string" then
        return ""
    end
    return value:gsub("^%s+", ""):gsub("%s+$", "")
end

local function ResolveAreaPriority(areaKey, areaLabel, innData)
    local selectedInnNameKey = innData and type(innData.name) == "string" and innData.name:lower() or ""
    local selectedZoneKey = innData and type(innData.zoneName) == "string" and innData.zoneName:lower() or ""

    if selectedInnNameKey ~= "" and areaKey == selectedInnNameKey then
        return 1
    end
    if selectedZoneKey ~= "" and areaKey == selectedZoneKey then
        return 2
    end
    if ns.Inns and ns.Inns:IsCityArea(areaLabel) then
        return 3
    end
    return 4
end

local function IsCitySection(areaKey, areaLabel, innData)
    if ns.Inns and ns.Inns:IsCityArea(areaLabel) then
        return true
    end
    if innData and innData.isCity and type(innData.name) == "string" and areaKey == innData.name:lower() then
        return true
    end
    return false
end

local function SortAreaGroups(left, right)
    if left.priority ~= right.priority then
        return left.priority < right.priority
    end
    return left.key < right.key
end

local function BuildSectionedEntries(players, innData)
    local entries = {}
    if not players or #players == 0 then
        return entries
    end

    local restingPlayers = {}
    local areaGroups = {}
    local areaGroupsByKey = {}
    local fallbackArea = (innData and TrimString(innData.zoneName)) or ""
    if fallbackArea == "" then
        fallbackArea = "Other"
    end

    for _, playerEntry in ipairs(players) do
        if playerEntry.isResting then
            table.insert(restingPlayers, playerEntry)
        else
            local areaLabel = TrimString(playerEntry.area)
            if areaLabel == "" then
                areaLabel = fallbackArea
            end
            local areaKey = areaLabel:lower()
            local group = areaGroupsByKey[areaKey]
            if not group then
                group = {
                    key = areaKey,
                    label = areaLabel,
                    priority = ResolveAreaPriority(areaKey, areaLabel, innData),
                    sectionKind = IsCitySection(areaKey, areaLabel, innData) and SectionKind.CITY or SectionKind.AREA,
                    players = {},
                }
                areaGroupsByKey[areaKey] = group
                table.insert(areaGroups, group)
            end
            table.insert(group.players, playerEntry)
        end
    end

    table.sort(areaGroups, SortAreaGroups)

    local isFirstSection = true

    if #restingPlayers > 0 then
        table.insert(entries, {
            rowKind = RowKind.HEADER,
            sectionKind = SectionKind.RESTING,
            label = "Resting",
            isFirstSection = isFirstSection,
        })
        isFirstSection = false
        for _, playerEntry in ipairs(restingPlayers) do
            table.insert(entries, {
                rowKind = RowKind.PLAYER,
                playerEntry = playerEntry,
            })
        end
    end

    for _, group in ipairs(areaGroups) do
        table.insert(entries, {
            rowKind = RowKind.HEADER,
            sectionKind = group.sectionKind,
            label = group.label,
            isFirstSection = isFirstSection,
        })
        isFirstSection = false
        for _, playerEntry in ipairs(group.players) do
            table.insert(entries, {
                rowKind = RowKind.PLAYER,
                playerEntry = playerEntry,
            })
        end
    end

    return entries
end

function PlayerList:SetTooltipState(nextState)
    self.tooltipState = nextState
    if nextState ~= TooltipState.ENABLED then
        HideOwnedTooltip()
    end
end

function PlayerList:ScheduleTooltipStateEvaluation()
    if self.restoreScheduled then
        return
    end
    self.restoreScheduled = true
    C_Timer.After(0, function()
        PlayerList.restoreScheduled = false
        if not PlayerList.frame or not PlayerList.frame:IsShown() then
            PlayerList.tooltipState = TooltipState.ENABLED
            return
        end
        if ns.PlayerActionMenu and ns.PlayerActionMenu:IsOpen() then
            PlayerList:SetTooltipState(TooltipState.SUPPRESSED_BY_MENU)
            return
        end
        if IsAnyMouseButtonPressed() then
            PlayerList:SetTooltipState(TooltipState.SUPPRESSED_BY_CLICK)
            return
        end
        PlayerList.tooltipState = TooltipState.ENABLED
        local row = PlayerList.hoveredRow
        if row and row:IsVisible() and row.playerEntry and row:IsMouseOver() then
            PlayerList:ShowRowTooltip(row)
        end
    end)
end

function PlayerList:HandleGlobalMouseDown()
    if not self.frame or not self.frame:IsShown() then
        return
    end
    self:SetTooltipState(TooltipState.SUPPRESSED_BY_CLICK)
end

function PlayerList:HandleGlobalMouseUp()
    if not self.frame or not self.frame:IsShown() then
        return
    end
    self:ScheduleTooltipStateEvaluation()
end

function PlayerList:ShowRowTooltip(row)
    local entry = row and row.playerEntry
    if not entry then
        return
    end
    if IsAnyMouseButtonPressed() then
        self:SetTooltipState(TooltipState.SUPPRESSED_BY_CLICK)
        return
    end
    if ns.PlayerActionMenu and ns.PlayerActionMenu:IsOpen() then
        self:SetTooltipState(TooltipState.SUPPRESSED_BY_MENU)
        return
    end
    if self.tooltipState ~= TooltipState.ENABLED then
        return
    end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(FormatClassColoredName(entry))
    if entry.isResting then
        local subzone = entry.restingSubzone or ""
        if entry.isSharedNetworkHost then
            if subzone ~= "" and subzone ~= entry.area then
                GameTooltip:AddLine("Resting (" .. subzone .. ", Auto-invite)", 0.2, 1, 0.35)
            else
                GameTooltip:AddLine("Resting (Auto-invite Host)", 0.2, 1, 0.35)
            end
        elseif subzone ~= "" and subzone ~= entry.area then
            GameTooltip:AddLine("Resting (" .. subzone .. ")", 0.2, 1, 0.35)
        else
            GameTooltip:AddLine("Resting", 0.2, 1, 0.35)
        end
    end
    if entry.taxiScore ~= nil then
        GameTooltip:AddLine("Taxi Score: " .. tostring(entry.taxiScore), 1, 0.82, 0)
    end
    if entry.level and entry.level > 0 then
        local classLabel = entry.className ~= "" and (" " .. entry.className) or ""
        GameTooltip:AddLine("Level " .. tostring(entry.level) .. classLabel, 0.9, 0.9, 0.9)
    end
    if entry.guild and entry.guild ~= "" then
        GameTooltip:AddLine("<" .. entry.guild .. ">", 0.65, 0.85, 0.65)
    end
    if entry.area and entry.area ~= "" then
        GameTooltip:AddLine(entry.area, 0.75, 0.75, 0.75)
    end
    if entry.isSharedNetworkHost then
        GameTooltip:AddLine("Click for Auto-Invite / Whisper / Invite", 0.2, 1, 0.2)
    else
        GameTooltip:AddLine("Click for Whisper / Preset / Invite", 0.2, 1, 0.2)
    end
    GameTooltip:Show()
end

function PlayerList:OnContextMenuClosed()
    if self.pendingSnapshot then
        local deferred = self.pendingSnapshot
        self.pendingSnapshot = nil
        self:RenderQuerySnapshot(deferred)
    end
    if IsAnyMouseButtonPressed() or self.tooltipState == TooltipState.SUPPRESSED_BY_CLICK then
        self:SetTooltipState(TooltipState.SUPPRESSED_BY_CLICK)
        return
    end
    self:ScheduleTooltipStateEvaluation()
end

function PlayerList:CreateRowFrame(button)
    if button.initialized then
        return
    end
    button.initialized = true
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    highlight:SetBlendMode("ADD")
    highlight:SetAlpha(ROW_HIGHLIGHT_ALPHA)
    button.HighlightTexture = highlight

    local levelText = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    levelText:SetPoint("RIGHT", button, "RIGHT", -6, 0)
    levelText:SetJustifyH("RIGHT")
    button.LevelText = levelText

    local nameText = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("LEFT", button, "LEFT", 6, 0)
    nameText:SetPoint("RIGHT", levelText, "LEFT", -6, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    button.NameText = nameText

    local headerText = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    headerText:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 4, 2)
    headerText:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -4, 2)
    headerText:SetJustifyH("LEFT")
    headerText:SetWordWrap(false)
    headerText:Hide()
    button.HeaderText = headerText

    button:SetScript("OnMouseDown", function(row)
        if not row.playerEntry then
            return
        end
        PlayerList:SetTooltipState(TooltipState.SUPPRESSED_BY_CLICK)
    end)

    button:SetScript("OnMouseUp", function(row)
        if not row.playerEntry then
            return
        end
        PlayerList:ScheduleTooltipStateEvaluation()
    end)

    button:SetScript("OnClick", function(row)
        if row.playerEntry then
            PlayerList:SetTooltipState(TooltipState.SUPPRESSED_BY_MENU)
            if GameTooltip:GetOwner() == row then
                GameTooltip:Hide()
            end
            ns.PlayerActionMenu:Show(row, row.playerEntry, PlayerList.currentInn)
            if not ns.PlayerActionMenu:IsOpen() then
                PlayerList:ScheduleTooltipStateEvaluation()
            end
        end
    end)

    button:SetScript("OnEnter", function(row)
        if not row.playerEntry then
            return
        end
        PlayerList.hoveredRow = row
        PlayerList:ShowRowTooltip(row)
    end)

    button:SetScript("OnLeave", function(row)
        if PlayerList.hoveredRow == row then
            PlayerList.hoveredRow = nil
        end
        if GameTooltip:GetOwner() == row then
            GameTooltip:Hide()
        end
    end)
end

function PlayerList:InitializeRowFrame(button, elementData)
    self:CreateRowFrame(button)

    if elementData and elementData.rowKind == RowKind.HEADER then
        if self.hoveredRow == button then
            self.hoveredRow = nil
        end
        if GameTooltip and GameTooltip:GetOwner() == button then
            GameTooltip:Hide()
        end
        button.playerEntry = nil
        button:EnableMouse(false)
        button.NameText:Hide()
        button.LevelText:Hide()
        if button.HighlightTexture then
            button.HighlightTexture:SetAlpha(0)
        end

        local color = SECTION_HEADER_COLORS[elementData.sectionKind] or SECTION_HEADER_COLORS[SectionKind.AREA]
        button.HeaderText:SetText(elementData.label or "")
        button.HeaderText:SetTextColor(color[1], color[2], color[3])
        button.HeaderText:Show()
        return
    end

    local playerEntry = elementData and elementData.playerEntry or nil
    button.playerEntry = playerEntry
    button:EnableMouse(playerEntry ~= nil)
    button.HeaderText:Hide()
    if button.HighlightTexture then
        button.HighlightTexture:SetAlpha(ROW_HIGHLIGHT_ALPHA)
    end
    button.NameText:Show()
    button.LevelText:Show()

    if not playerEntry then
        button.NameText:SetText("")
        button.LevelText:SetText("")
        return
    end

    button.NameText:SetText(FormatClassColoredName(playerEntry))
    if playerEntry.isSharedNetworkHost then
        button.LevelText:SetText("Auto-invite")
        button.LevelText:SetTextColor(0.25, 0.95, 0.8)
    elseif playerEntry.isResting then
        button.LevelText:SetText("Resting")
        button.LevelText:SetTextColor(0.2, 1, 0.35)
    elseif playerEntry.level and playerEntry.level > 0 then
        button.LevelText:SetText("Lv " .. tostring(playerEntry.level))
        button.LevelText:SetTextColor(1, 0.82, 0)
    else
        button.LevelText:SetText("")
    end
end

function PlayerList:Build(parentFrame)
    if self.frame then
        return self.frame
    end

    local frame = CreateFrame("Frame", "LiminalWebPlayerList", parentFrame, "BackdropTemplate")
    frame:SetSize(POPUP_WIDTH, POPUP_HEIGHT)
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(parentFrame:GetFrameLevel() + 40)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 24,
        insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })
    frame:Hide()

    local titleText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleText:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -12)
    titleText:SetPoint("RIGHT", frame, "TOPRIGHT", -34, -12)
    titleText:SetJustifyH("LEFT")
    titleText:SetWordWrap(false)
    frame.TitleText = titleText

    local subtitleText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitleText:SetPoint("TOPLEFT", titleText, "BOTTOMLEFT", 0, -2)
    subtitleText:SetPoint("RIGHT", frame, "TOPRIGHT", -82, -26)
    subtitleText:SetJustifyH("LEFT")
    subtitleText:SetWordWrap(false)
    subtitleText:SetTextColor(0.72, 0.72, 0.72)
    frame.SubtitleText = subtitleText

    local closeButton = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    closeButton:SetSize(24, 24)
    closeButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)
    closeButton:SetScript("OnClick", function()
        ns.WindowStateMachine:ClosePlayerList()
    end)

    local refreshButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    refreshButton:SetSize(64, 20)
    refreshButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -28)
    refreshButton:SetText("Refresh")
    refreshButton:SetScript("OnClick", function()
        if PlayerList.currentInn then
            ns.DiscoveryManager:QueryInn(PlayerList.currentInn, true)
        end
    end)
    frame.RefreshButton = refreshButton

    local divider = frame:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(0.45, 0.40, 0.30, 0.6)
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -52)
    divider:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -52)

    local scrollBox = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -56)
    scrollBox:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -28, 12)

    local scrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 6, -2)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 6, 2)

    local scrollView = CreateScrollBoxListLinearView(2, 2, 2, 2, 2)
    scrollView:SetElementExtentCalculator(function(_, elementData)
        if elementData and elementData.rowKind == RowKind.HEADER then
            if elementData.isFirstSection then
                return HEADER_ROW_HEIGHT
            end
            return HEADER_ROW_HEIGHT_SPACED
        end
        return ROW_HEIGHT
    end)
    scrollView:SetElementInitializer("Button", function(button, elementData)
        PlayerList:InitializeRowFrame(button, elementData)
    end)
    scrollView:SetElementResetter(function(button)
        if PlayerList.hoveredRow == button then
            PlayerList.hoveredRow = nil
        end
        if GameTooltip and GameTooltip:GetOwner() == button then
            GameTooltip:Hide()
        end
        button.playerEntry = nil
        button:EnableMouse(false)
        if button.HighlightTexture then
            button.HighlightTexture:SetAlpha(0)
        end
        if button.HeaderText then
            button.HeaderText:Hide()
        end
        if button.NameText then
            button.NameText:Hide()
        end
        if button.LevelText then
            button.LevelText:Hide()
        end
    end)

    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, scrollView)

    local statusText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("CENTER", scrollBox, "CENTER", 0, 0)
    statusText:SetWidth(POPUP_WIDTH - 48)
    statusText:SetJustifyH("CENTER")
    statusText:SetTextColor(0.8, 0.8, 0.8)
    statusText:Hide()
    frame.StatusText = statusText

    local mouseEventFrame = CreateFrame("Frame", nil, frame)
    mouseEventFrame:SetScript("OnEvent", function(_, eventName)
        if eventName == "GLOBAL_MOUSE_DOWN" then
            PlayerList:HandleGlobalMouseDown()
        elseif eventName == "GLOBAL_MOUSE_UP" then
            PlayerList:HandleGlobalMouseUp()
        end
    end)

    frame:SetScript("OnShow", function()
        PlayerList.tooltipState = TooltipState.ENABLED
        mouseEventFrame:RegisterEvent("GLOBAL_MOUSE_DOWN")
        mouseEventFrame:RegisterEvent("GLOBAL_MOUSE_UP")
    end)

    frame:SetScript("OnHide", function()
        mouseEventFrame:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        mouseEventFrame:UnregisterEvent("GLOBAL_MOUSE_UP")
        PlayerList.hoveredRow = nil
        PlayerList.pendingSnapshot = nil
        PlayerList.lastRenderedInnID = nil
        PlayerList.tooltipState = TooltipState.ENABLED
        if ns.PlayerActionMenu then
            ns.PlayerActionMenu:Close()
        end
    end)

    self.frame = frame
    self.mouseEventFrame = mouseEventFrame
    self.scrollBox = scrollBox
    self.scrollBar = scrollBar
    self.scrollView = scrollView
    return frame
end

function PlayerList:AnchorToPin(anchorPin, containerFrame)
    if not self.frame then
        return
    end
    self.frame:ClearAllPoints()
    if not anchorPin or not containerFrame then
        self.frame:SetPoint("CENTER", containerFrame or UIParent, "CENTER")
        return
    end

    local pinCenterX, pinCenterY = anchorPin:GetCenter()
    local containerLeft = containerFrame:GetLeft()
    local containerRight = containerFrame:GetRight()
    local containerTop = containerFrame:GetTop()
    local containerBottom = containerFrame:GetBottom()

    if not pinCenterX or not containerRight or not containerLeft or not containerTop or not containerBottom then
        self.frame:SetPoint("TOPLEFT", anchorPin, "TOPRIGHT", MARGIN, 0)
        return
    end

    local fitsRight = (pinCenterX + 14 + POPUP_WIDTH) <= containerRight
    local fitsBottom = (pinCenterY - POPUP_HEIGHT) >= containerBottom

    if fitsRight and fitsBottom then
        self.frame:SetPoint("TOPLEFT", anchorPin, "TOPRIGHT", MARGIN, 8)
    elseif fitsRight and not fitsBottom then
        self.frame:SetPoint("BOTTOMLEFT", anchorPin, "BOTTOMRIGHT", MARGIN, -8)
    elseif not fitsRight and fitsBottom then
        self.frame:SetPoint("TOPRIGHT", anchorPin, "TOPLEFT", -MARGIN, 8)
    else
        self.frame:SetPoint("BOTTOMRIGHT", anchorPin, "BOTTOMLEFT", -MARGIN, -8)
    end
end

function PlayerList:UpdateRefreshButtonState()
    if not self.frame then
        return
    end
    local remaining = ns.DiscoveryManager:GetCooldownRemaining()
    if remaining > 0.2 then
        self.frame.RefreshButton:Disable()
        self.frame.RefreshButton:SetText(string.format("%ds", math.ceil(remaining)))
    else
        self.frame.RefreshButton:Enable()
        self.frame.RefreshButton:SetText("Refresh")
    end
end

function PlayerList:EnsureCooldownTicker()
    if self.cooldownTicker then
        return
    end
    self.cooldownTicker = C_Timer.NewTicker(0.5, function()
        if not self.frame or not self.frame:IsShown() then
            StopCooldownTicker()
            return
        end
        self:UpdateRefreshButtonState()
        local remaining = ns.DiscoveryManager:GetCooldownRemaining()
        if remaining <= 0 then
            StopCooldownTicker()
            if ns.QueryStateMachine.state == ns.QueryStateMachine.QueryState.THROTTLED then
                self.frame.StatusText:SetText("Ready. Click Refresh to search.")
            end
        elseif ns.QueryStateMachine.state == ns.QueryStateMachine.QueryState.THROTTLED then
            self.frame.StatusText:SetText(string.format("Search cooling down (%ds). Click Refresh when ready.", math.ceil(remaining)))
        end
    end)
end

function PlayerList:RenderQuerySnapshot(snapshot)
    if not self.frame or not self.frame:IsShown() then
        return
    end

    local innData = snapshot.innData or self.currentInn
    local innID = innData and innData.id or nil
    local sameInn = innID ~= nil and innID == self.lastRenderedInnID

    if sameInn and ns.PlayerActionMenu and ns.PlayerActionMenu:IsOpen() then
        self.pendingSnapshot = snapshot
        return
    end

    self.pendingSnapshot = nil
    self.lastRenderedInnID = innID

    local zoneName = (innData and innData.zoneName) or "zone"
    local targetLabel = ns.Database:Get("magesOnly") and "Mages" or "players"
    local QueryState = ns.QueryStateMachine.QueryState

    local dataProvider = CreateDataProvider()
    local sectionedEntries = BuildSectionedEntries(snapshot.players, innData)
    if #sectionedEntries > 0 then
        dataProvider:InsertTable(sectionedEntries)
    end
    local retainScroll = sameInn and ((ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition) or true) or false
    self.scrollView:SetDataProvider(dataProvider, retainScroll)

    if snapshot.state == QueryState.QUERYING then
        self.frame.SubtitleText:SetText("Searching " .. zoneName .. "...")
        self.frame.StatusText:SetText("Searching for online " .. targetLabel .. " in " .. zoneName .. "...")
        self.frame.StatusText:Show()
    elseif snapshot.state == QueryState.READY then
        local count = snapshot.players and #snapshot.players or 0
        local countLabel = FormatPlayerCount(count, snapshot.isCapped)
        local cacheSuffix = snapshot.fromCache and " (cached)" or ""
        self.frame.SubtitleText:SetText(string.format("%s %s in %s%s", countLabel, targetLabel, zoneName, cacheSuffix))
        if count == 0 then
            self.frame.StatusText:SetText("No online " .. targetLabel .. " found in " .. zoneName .. ".")
            self.frame.StatusText:Show()
        else
            self.frame.StatusText:Hide()
        end
    elseif snapshot.state == QueryState.THROTTLED then
        local count = snapshot.players and #snapshot.players or 0
        local waitSeconds = math.ceil(snapshot.cooldownRemaining or ns.DiscoveryManager:GetCooldownRemaining())
        if count > 0 then
            local countLabel = FormatPlayerCount(count, snapshot.isCapped)
            local sourceSuffix = snapshot.fromCache and " (cached)" or " (Shared Network)"
            self.frame.SubtitleText:SetText(string.format("%s %s in %s%s", countLabel, targetLabel, zoneName, sourceSuffix))
            self.frame.StatusText:Hide()
        else
            self.frame.SubtitleText:SetText(zoneName)
            self.frame.StatusText:SetText(string.format("Search cooling down (%ds). Click Refresh when ready.", waitSeconds))
            self.frame.StatusText:Show()
        end
    elseif snapshot.state == QueryState.TIMED_OUT then
        local count = snapshot.players and #snapshot.players or 0
        if count > 0 then
            local countLabel = FormatPlayerCount(count, false)
            self.frame.SubtitleText:SetText(string.format("%s %s in %s (Shared Network)", countLabel, targetLabel, zoneName))
            self.frame.StatusText:Hide()
        else
            self.frame.SubtitleText:SetText(zoneName)
            self.frame.StatusText:SetText("Search timed out. Click Refresh to try again.")
            self.frame.StatusText:Show()
        end
    end

    self:UpdateRefreshButtonState()
    if ns.DiscoveryManager:GetCooldownRemaining() > 0 then
        self:EnsureCooldownTicker()
    else
        StopCooldownTicker()
    end
end

function PlayerList:SyncWithWindowState(windowSnapshot, containerFrame)
    if not self.frame then
        return
    end
    local PanelState = ns.WindowStateMachine.PanelState
    if windowSnapshot.windowState == PanelState.OPEN and windowSnapshot.playerListState == PanelState.OPEN and windowSnapshot.selectedInn then
        self.currentInn = windowSnapshot.selectedInn
        self.frame.TitleText:SetText(windowSnapshot.selectedInn.name)
        self:AnchorToPin(windowSnapshot.selectedAnchor, containerFrame)
        self.frame:Show()
        self:RenderQuerySnapshot({
            state = ns.QueryStateMachine.state,
            innData = ns.QueryStateMachine.innData or windowSnapshot.selectedInn,
            players = ns.QueryStateMachine.players,
            fromCache = ns.QueryStateMachine.fromCache,
            isCapped = ns.QueryStateMachine.isCapped,
            cooldownRemaining = ns.QueryStateMachine.cooldownRemaining,
        })
    else
        StopCooldownTicker()
        self.currentInn = nil
        self.hoveredRow = nil
        self.pendingSnapshot = nil
        self.lastRenderedInnID = nil
        self.frame:Hide()
        if ns.PlayerActionMenu then
            ns.PlayerActionMenu:Close()
        end
    end
end

function PlayerList:OnInitialize()
    ns.QueryStateMachine:Subscribe(function(snapshot)
        PlayerList:RenderQuerySnapshot(snapshot)
    end)

    ns.PlayerActionMenu:SubscribeClosed(function()
        PlayerList:OnContextMenuClosed()
    end)
end
