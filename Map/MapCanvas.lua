local _, ns = ...

if not MapCanvasMixin then
    ns:EnsureBlizzardAddonLoaded("Blizzard_MapCanvas")
end

LiminalWebMapCanvasMixin = CreateFromMixins(MapCanvasMixin)

function LiminalWebMapCanvasMixin:OnLoad()
    MapCanvasMixin.OnLoad(self)

    local levelsManager = self:GetPinFrameLevelsManager()
    if levelsManager then
        levelsManager:AddFrameLevel("PIN_FRAME_LEVEL_MAP_EXPLORATION")
        levelsManager:AddFrameLevel("PIN_FRAME_LEVEL_MAP_HIGHLIGHT")
        levelsManager:AddFrameLevel("PIN_FRAME_LEVEL_AREA_POI")
    end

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
end

function LiminalWebMapCanvasMixin:SetMapID(mapID)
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
