local _, ns = ...

local MainFrame = ns:RegisterModule("MainFrame")

local WINDOW_WIDTH = 860
local WINDOW_HEIGHT = 590

MainFrame.frame = nil
MainFrame.mapCanvas = nil
MainFrame.syncingVisibility = false

local function ResolveInitialMapID()
    local mode = ns.Database:Get("defaultMapMode")
    if mode == ns.Database.DefaultMapMode.WORLD then
        return ns.constants.WORLD_MAP_ID
    end

    if mode == ns.Database.DefaultMapMode.CURRENT_CONTINENT then
        if C_Map and C_Map.GetBestMapForUnit then
            local playerMapID = C_Map.GetBestMapForUnit("player")
            if playerMapID and C_Map.GetMapInfo then
                local currentID = playerMapID
                for _ = 1, 6 do
                    local info = C_Map.GetMapInfo(currentID)
                    if not info then
                        break
                    end
                    if Enum and Enum.UIMapType and info.mapType == Enum.UIMapType.Continent then
                        return currentID
                    end
                    if not info.parentMapID or info.parentMapID == 0 or info.parentMapID == ns.constants.WORLD_MAP_ID then
                        return currentID
                    end
                    currentID = info.parentMapID
                end
            end
        end
        return ns.constants.WORLD_MAP_ID
    end

    local savedMapID = ns.Database:Get("lastMapID")
    if savedMapID and C_Map and C_Map.MapHasArt and C_Map.MapHasArt(savedMapID) then
        return savedMapID
    end
    return ns.constants.WORLD_MAP_ID
end

local function ConfigureSettingsButtonTextures(button)
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("QuestLog-icon-setting") then
        button:SetNormalAtlas("QuestLog-icon-setting")
        button:SetHighlightAtlas("QuestLog-icon-setting")
    else
        button:SetNormalTexture(ns.constants.SETTINGS_ICON_FALLBACK)
        button:SetHighlightTexture(ns.constants.SETTINGS_ICON_FALLBACK)
    end
    local highlight = button:GetHighlightTexture()
    if highlight then
        highlight:SetAlpha(0.45)
    end
end

local function HideOwnedTooltip(rootFrame)
    if not rootFrame or not GameTooltip or not GameTooltip:IsShown() then
        return
    end
    local owner = GameTooltip:GetOwner()
    if owner and (owner == rootFrame or (owner.IsDescendantOf and owner:IsDescendantOf(rootFrame))) then
        GameTooltip:Hide()
    end
end

function MainFrame:UpdateStatusBadges()
    if not self.frame or not self.frame.StatusText then
        return
    end
    if not ns.Database:Get("showStatusBadges") then
        self.frame.StatusText:Hide()
        if ns.PartyTeleportButton then
            ns.PartyTeleportButton:UpdateState()
        end
        return
    end

    local scrollCount = 0
    if C_Item and C_Item.GetItemCount then
        scrollCount = C_Item.GetItemCount(ns.constants.SCROLL_ITEM_ID, false, false, false) or 0
    elseif GetItemCount then
        scrollCount = GetItemCount(ns.constants.SCROLL_ITEM_ID) or 0
    end

    local restingText = IsResting() and "|cff44dd44Resting|r" or "|cffcc6666Not Resting|r"
    local scrollColor = scrollCount > 0 and "|cffffffff" or "|cffcc6666"
    self.frame.StatusText:SetText(string.format("Scrolls: %s%d|r  |  %s", scrollColor, scrollCount, restingText))
    self.frame.StatusText:Show()

    if ns.PartyTeleportButton then
        ns.PartyTeleportButton:UpdateState()
    end
end

function MainFrame:OnMapChanged(mapID)
    if not self.frame or not self.frame.MapLocationText then
        return
    end
    local locationName = ""
    if mapID and C_Map and C_Map.GetMapInfo then
        local info = C_Map.GetMapInfo(mapID)
        if info and info.name then
            locationName = info.name
        end
    end
    self.frame.MapLocationText:SetText(locationName ~= "" and ("- " .. locationName) or "")
end

function MainFrame:RestorePosition()
    local pos = ns.Database:Get("windowPosition")
    self.frame:ClearAllPoints()
    if type(pos) == "table" and pos.point and pos.relativePoint and pos.x and pos.y then
        self.frame:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
    else
        self.frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
end

function MainFrame:SavePosition()
    local point, _, relativePoint, x, y = self.frame:GetPoint(1)
    if point and relativePoint then
        ns.Database:Set("windowPosition", {
            point = point,
            relativePoint = relativePoint,
            x = x,
            y = y,
        })
    end
end

function MainFrame:Build()
    if self.frame then
        return self.frame
    end

    local frame = CreateFrame("Frame", "LiminalWebFrame", UIParent, "ButtonFrameTemplate")
    frame:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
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
        titleText:SetText("Liminal Web")

        local mapLocationText = titleContainer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        mapLocationText:SetPoint("LEFT", titleText, "RIGHT", 8, 0)
        mapLocationText:SetTextColor(0.75, 0.75, 0.75)
        frame.MapLocationText = mapLocationText
    end

    local settingsButton = CreateFrame("Button", nil, titleContainer)
    settingsButton:SetSize(20, 20)
    if frame.CloseButton then
        settingsButton:SetPoint("RIGHT", frame.CloseButton, "LEFT", -4, 0)
        settingsButton:SetFrameLevel(math.max(titleContainer:GetFrameLevel(), frame.CloseButton:GetFrameLevel()) + 1)
    else
        settingsButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -28, -4)
    end
    ConfigureSettingsButtonTextures(settingsButton)
    settingsButton:SetScript("OnClick", function()
        ns.WindowStateMachine:ToggleSettings()
    end)
    settingsButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:SetText("Settings", 1, 0.82, 0)
        GameTooltip:AddLine("Open or close Liminal Web settings.", 0.9, 0.9, 0.9)
        GameTooltip:Show()
    end)
    settingsButton:SetScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then
            GameTooltip:Hide()
        end
    end)
    frame.SettingsButton = settingsButton

    local statusText = titleContainer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("RIGHT", settingsButton, "LEFT", -12, 0)
    statusText:SetJustifyH("RIGHT")
    frame.StatusText = statusText

    frame:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        MainFrame:SavePosition()
    end)

    if frame.CloseButton then
        frame.CloseButton:SetScript("OnClick", function()
            ns.WindowStateMachine:CloseWindow()
        end)
    end

    frame:SetScript("OnHide", function()
        if not MainFrame.syncingVisibility then
            ns.WindowStateMachine:CloseWindow()
        end
    end)

    local mapHost = frame.Inset or frame
    local mapCanvas = CreateFrame("Frame", "LiminalWebMapCanvas", mapHost, "LiminalWebMapCanvasTemplate")
    mapCanvas:SetPoint("TOPLEFT", mapHost, "TOPLEFT", 2, -2)
    mapCanvas:SetPoint("BOTTOMRIGHT", mapHost, "BOTTOMRIGHT", -2, 2)
    mapCanvas:Show()

    self.frame = frame
    self.mapCanvas = mapCanvas

    ns.PlayerList:Build(frame)
    ns.SettingsDrawer:Build(frame)
    if ns.FavoritesPanel then
        ns.FavoritesPanel:Build(frame)
    end
    if ns.PartyTeleportButton then
        ns.PartyTeleportButton:Build(frame, titleContainer, statusText, settingsButton)
    end

    table.insert(UISpecialFrames, "LiminalWebFrame")
    self:RestorePosition()
    return frame
end

function MainFrame:SyncWithWindowState(snapshot)
    local PanelState = ns.WindowStateMachine.PanelState
    local isInCombatLockdown = InCombatLockdown and InCombatLockdown()
    if snapshot.windowState == PanelState.OPEN then
        if isInCombatLockdown then
            return
        end
        if not self.frame then
            self:Build()
        end
    elseif not self.frame then
        return
    end

    self.syncingVisibility = true
    if snapshot.windowState == PanelState.OPEN then
        if not self.frame:IsShown() then
            local initialMapID = ResolveInitialMapID()
            self.mapCanvas:SetMapID(initialMapID)
            self.mapCanvas:Show()
            self.frame:Show()
            if self.mapCanvas.OnFrameSizeChanged then
                self.mapCanvas:OnFrameSizeChanged()
            end
            if self.mapCanvas.ScrollContainer and self.mapCanvas.ScrollContainer.OnCanvasSizeChanged then
                self.mapCanvas.ScrollContainer:OnCanvasSizeChanged()
            end
            self:OnMapChanged(self.mapCanvas:GetMapID())
        end
        self:UpdateStatusBadges()
    else
        HideOwnedTooltip(self.frame)
        if self.frame:IsShown() and not isInCombatLockdown then
            self.frame:StopMovingOrSizing()
            self.frame:Hide()
        end
    end
    self.syncingVisibility = false

    ns.SettingsDrawer:SyncWithWindowState(snapshot)
    if ns.FavoritesPanel then
        ns.FavoritesPanel:SyncWithWindowState(snapshot)
    end
    ns.PlayerList:SyncWithWindowState(snapshot, self.mapCanvas)
end

function MainFrame:OnInitialize()
    ns.WindowStateMachine:Subscribe(function(snapshot)
        MainFrame:SyncWithWindowState(snapshot)
    end)

    ns.Events:RegisterEvent("PLAYER_UPDATE_RESTING", function()
        if MainFrame.frame and MainFrame.frame:IsShown() then
            MainFrame:UpdateStatusBadges()
        end
    end)

    ns.Events:RegisterEvent("BAG_UPDATE_DELAYED", function()
        if MainFrame.frame and MainFrame.frame:IsShown() then
            MainFrame:UpdateStatusBadges()
        end
    end)

    SLASH_LIMINALWEB1 = "/liminalweb"
    SLASH_LIMINALWEB2 = "/lw"
    SlashCmdList["LIMINALWEB"] = function()
        ns.WindowStateMachine:ToggleWindow()
    end
end

function LiminalWeb_ToggleFrame()
    ns.WindowStateMachine:ToggleWindow()
end
