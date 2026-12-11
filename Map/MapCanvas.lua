local _, ns = ...

if not MapCanvasMixin then
    ns:EnsureBlizzardAddonLoaded("Blizzard_MapCanvas")
end

LiminalWebMapCanvasMixin = CreateFromMixins(MapCanvasMixin)

local CONTINENT_BUTTONS = {
    { label = "Azeroth", mapID = ns.constants.WORLD_MAP_ID },
    { label = "Eastern Kingdoms", mapID = ns.constants.EASTERN_KINGDOMS_MAP_ID },
    { label = "Kalimdor", mapID = ns.constants.KALIMDOR_MAP_ID },
    { label = "Zephras Isle", mapID = ns.constants.ZEPHRAS_ISLE_MAP_ID },
}

local CONTINENT_BUTTON_WIDTH = 118
local CONTINENT_BUTTON_HEIGHT = 22
local CONTINENT_BUTTON_SPACING = 4
local CONTINENT_CONTAINER_BOTTOM_MARGIN = 10

local function ResolveHighlightedShortcutMapID(mapID)
    if not mapID then
        return ns.constants.WORLD_MAP_ID
    end
    if mapID == ns.constants.WORLD_MAP_ID
        or mapID == ns.constants.EASTERN_KINGDOMS_MAP_ID
        or mapID == ns.constants.KALIMDOR_MAP_ID
        or mapID == ns.constants.ZEPHRAS_ISLE_MAP_ID
    then
        return mapID
    end
    if C_Map and C_Map.GetMapInfo then
        local currentID = mapID
        for _ = 1, 6 do
            local info = C_Map.GetMapInfo(currentID)
            if not info then
                break
            end
            if currentID == ns.constants.EASTERN_KINGDOMS_MAP_ID
                or currentID == ns.constants.KALIMDOR_MAP_ID
                or currentID == ns.constants.ZEPHRAS_ISLE_MAP_ID
            then
                return currentID
            end
            if not info.parentMapID or info.parentMapID == 0 then
                break
            end
            currentID = info.parentMapID
        end
    end
    return nil
end

local function CreateContinentShortcutButton(parent, entry, xOffset, mapCanvas)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(CONTINENT_BUTTON_WIDTH, CONTINENT_BUTTON_HEIGHT)
    button:SetPoint("LEFT", parent, "LEFT", xOffset, 0)
    button:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 10,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    button:SetBackdropColor(0.08, 0.07, 0.06, 0.82)
    button:SetBackdropBorderColor(0.55, 0.48, 0.34, 0.85)

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
    highlight:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
    highlight:SetColorTexture(1, 0.86, 0.45, 0.18)

    local labelText = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    labelText:SetPoint("LEFT", button, "LEFT", 6, 0)
    labelText:SetPoint("RIGHT", button, "RIGHT", -6, 0)
    labelText:SetJustifyH("CENTER")
    labelText:SetWordWrap(false)
    labelText:SetText(entry.label)
    button.LabelText = labelText
    button.targetMapID = entry.mapID

    button:SetScript("OnClick", function()
        mapCanvas:SetMapID(entry.mapID)
    end)

    return button
end

function LiminalWebMapCanvasMixin:BuildContinentShortcuts()
    if self.continentShortcutContainer then
        return
    end
    local host = self.BorderFrame or self
    local totalWidth = #CONTINENT_BUTTONS * CONTINENT_BUTTON_WIDTH
        + (#CONTINENT_BUTTONS - 1) * CONTINENT_BUTTON_SPACING
    local container = CreateFrame("Frame", nil, host)
    container:SetSize(totalWidth, CONTINENT_BUTTON_HEIGHT)
    container:SetPoint("BOTTOM", self, "BOTTOM", 0, CONTINENT_CONTAINER_BOTTOM_MARGIN)
    container:SetFrameLevel(math.max(host:GetFrameLevel(), self:GetFrameLevel()) + 25)

    self.continentButtons = {}
    for index, entry in ipairs(CONTINENT_BUTTONS) do
        local xOffset = (index - 1) * (CONTINENT_BUTTON_WIDTH + CONTINENT_BUTTON_SPACING)
        local button = CreateContinentShortcutButton(container, entry, xOffset, self)
        table.insert(self.continentButtons, button)
    end

    self.continentShortcutContainer = container
    self:RefreshContinentShortcutsVisibility()
end

function LiminalWebMapCanvasMixin:RefreshContinentShortcutsVisibility()
    if not self.continentShortcutContainer then
        return
    end
    if ns.Database and ns.Database:Get("showContinentShortcuts") then
        self.continentShortcutContainer:Show()
    else
        self.continentShortcutContainer:Hide()
    end
end

function LiminalWebMapCanvasMixin:UpdateContinentShortcutHighlights(mapID)
    if not self.continentButtons then
        return
    end
    local activeMapID = ResolveHighlightedShortcutMapID(mapID)
    for _, button in ipairs(self.continentButtons) do
        local isActive = activeMapID ~= nil and button.targetMapID == activeMapID
        if isActive then
            button:SetBackdropColor(0.22, 0.17, 0.08, 0.94)
            button:SetBackdropBorderColor(1, 0.82, 0.2, 1)
            button.LabelText:SetTextColor(1, 0.84, 0.18)
        else
            button:SetBackdropColor(0.08, 0.07, 0.06, 0.82)
            button:SetBackdropBorderColor(0.55, 0.48, 0.34, 0.85)
            button.LabelText:SetTextColor(0.92, 0.9, 0.84)
        end
    end
end

function LiminalWebMapCanvasMixin:SetHoveredPin(pin)
    self.hoveredPin = pin
    self:SetShouldNavigateOnClick(false)
end

function LiminalWebMapCanvasMixin:ClearHoveredPin(pin)
    if pin == nil or self.hoveredPin == pin then
        self.hoveredPin = nil
        self:SetShouldNavigateOnClick(true)
    end
end

function LiminalWebMapCanvasMixin:NavigateToParentMap()
    if self.hoveredPin then
        return
    end
    if MapCanvasMixin.NavigateToParentMap then
        MapCanvasMixin.NavigateToParentMap(self)
    else
        self:NavigateUp()
    end
end

function LiminalWebMapCanvasMixin:OnLoad()
    MapCanvasMixin.OnLoad(self)

    local levelsManager = self:GetPinFrameLevelsManager()
    if levelsManager then
        levelsManager:AddFrameLevel("PIN_FRAME_LEVEL_MAP_EXPLORATION")
        levelsManager:AddFrameLevel("PIN_FRAME_LEVEL_MAP_HIGHLIGHT")
        levelsManager:AddFrameLevel("PIN_FRAME_LEVEL_AREA_POI")
        levelsManager:AddFrameLevel("PIN_FRAME_LEVEL_PLAYER_ARROW")
    end

    self.hoveredPin = nil
    self:SetShouldZoomInOnClick(false)
    self:SetShouldPanOnClick(false)
    self:SetShouldNavigateOnClick(true)
    self:SetShouldZoomInstantly(true)

    if not MapExplorationDataProviderMixin or not MapHighlightDataProviderMixin then
        ns:EnsureBlizzardAddonLoaded("Blizzard_SharedMapDataProviders")
    end
    if MapExplorationDataProviderMixin then
        self:AddDataProvider(CreateFromMixins(MapExplorationDataProviderMixin))
    end
    if MapHighlightDataProviderMixin then
        self:AddDataProvider(CreateFromMixins(MapHighlightDataProviderMixin))
    end

    self.hearthstoneProvider = ns.HearthstonePinProvider:Create()
    self:AddDataProvider(self.hearthstoneProvider)

    if ns.PlayerArrowPinProvider then
        self.playerArrowProvider = ns.PlayerArrowPinProvider:Create()
        self:AddDataProvider(self.playerArrowProvider)
    end

    self:BuildContinentShortcuts()

    self:HookScript("OnHide", function(canvas)
        canvas:ClearHoveredPin(nil)
    end)
end

function LiminalWebMapCanvasMixin:SetMapID(mapID)
    self:ClearHoveredPin(nil)
    local resolvedMapID = mapID or ns.constants.WORLD_MAP_ID
    if resolvedMapID == ns.constants.COSMIC_MAP_ID then
        resolvedMapID = ns.constants.WORLD_MAP_ID
    elseif C_Map and C_Map.GetMapInfo then
        local info = C_Map.GetMapInfo(resolvedMapID)
        if info and Enum and Enum.UIMapType and info.mapType == Enum.UIMapType.Cosmic then
            resolvedMapID = ns.constants.WORLD_MAP_ID
        end
    end

    local previousMapID = self:GetMapID()
    MapCanvasMixin.SetMapID(self, resolvedMapID)
    self:UpdateContinentShortcutHighlights(resolvedMapID)

    if previousMapID ~= resolvedMapID then
        ns.Database:Set("lastMapID", resolvedMapID)
        if ns.WindowStateMachine then
            ns.WindowStateMachine:ClosePlayerList()
        end
        if ns.MainFrame and ns.MainFrame.OnMapChanged then
            ns.MainFrame:OnMapChanged(resolvedMapID)
        end
    end
end

function LiminalWebMapCanvasMixin:NavigateUp()
    if self.hoveredPin then
        return
    end
    local currentMapID = self:GetMapID()
    if not currentMapID or currentMapID == ns.constants.WORLD_MAP_ID then
        return
    end
    if C_Map and C_Map.GetMapInfo then
        local info = C_Map.GetMapInfo(currentMapID)
        if info and info.parentMapID and info.parentMapID ~= 0 then
            self:SetMapID(info.parentMapID)
            return
        end
    end
    self:SetMapID(ns.constants.WORLD_MAP_ID)
end

function LiminalWebMapCanvasMixin:RefreshHearthstonePins()
    if self.hearthstoneProvider then
        self.hearthstoneProvider:RefreshAllData()
    end
end
