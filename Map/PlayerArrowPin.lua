local _, ns = ...

if not MapCanvasPinMixin then
    ns:EnsureBlizzardAddonLoaded("Blizzard_MapCanvas")
end

LiminalWebPlayerArrowPinMixin = CreateFromMixins(MapCanvasPinMixin)

local UPDATE_INTERVAL_SECONDS = 0.05
local ARROW_FALLBACK_TEXTURE = "Interface\\Minimap\\MinimapArrow"
local ARROW_ATLAS_CANDIDATES = {
    "UI-HUD-Minimap-Arrow-Player",
    "UI-WorldMapArrow",
}

local function ApplyArrowTexture(texture)
    if not texture then
        return
    end
    if C_Texture and C_Texture.GetAtlasInfo then
        for _, atlasName in ipairs(ARROW_ATLAS_CANDIDATES) do
            if C_Texture.GetAtlasInfo(atlasName) then
                texture:SetAtlas(atlasName, false)
                return
            end
        end
    end
    texture:SetTexture(ARROW_FALLBACK_TEXTURE)
end

local function ComputePlayerPositionOnMap(targetMapID)
    if not targetMapID or not C_Map or not C_Map.GetBestMapForUnit or not C_Map.GetPlayerMapPosition then
        return nil, nil
    end

    local rawPlayerMapID = C_Map.GetBestMapForUnit("player")
    if not ns.SecretGuards:CanRead(rawPlayerMapID) or type(rawPlayerMapID) ~= "number" then
        return nil, nil
    end

    local position = C_Map.GetPlayerMapPosition(rawPlayerMapID, "player")
    if not position or not ns.SecretGuards:CanRead(position) then
        return nil, nil
    end

    local rawX, rawY = position:GetXY()
    if not ns.SecretGuards:CanRead(rawX) or not ns.SecretGuards:CanRead(rawY) then
        return nil, nil
    end
    if type(rawX) ~= "number" or type(rawY) ~= "number" or (rawX == 0 and rawY == 0) then
        return nil, nil
    end

    if rawPlayerMapID == targetMapID then
        return rawX, rawY
    end

    if C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos then
        local continentID, worldPosition = C_Map.GetWorldPosFromMapPos(rawPlayerMapID, position)
        if continentID and worldPosition then
            local _, projectedPos = C_Map.GetMapPosFromWorldPos(continentID, worldPosition, targetMapID)
            if projectedPos and ns.SecretGuards:CanRead(projectedPos) then
                local projX, projY = projectedPos:GetXY()
                if ns.SecretGuards:CanRead(projX) and ns.SecretGuards:CanRead(projY)
                    and type(projX) == "number" and type(projY) == "number"
                    and projX >= 0 and projX <= 1 and projY >= 0 and projY <= 1
                then
                    return projX, projY
                end
            end
        end
    end

    return nil, nil
end

function LiminalWebPlayerArrowPinMixin:OnLoad()
    self:UseFrameLevelType("PIN_FRAME_LEVEL_PLAYER_ARROW")
    self:SetScalingLimits(1, 0.85, 1.35)
    self:EnableMouse(false)
    ApplyArrowTexture(self.Arrow)
    self.elapsedSinceUpdate = 0
end

function LiminalWebPlayerArrowPinMixin:UpdatePlayerPosition()
    local mapCanvas = self:GetMap()
    if not mapCanvas or not mapCanvas:IsVisible() then
        return
    end
    local targetMapID = mapCanvas:GetMapID()
    local normX, normY = ComputePlayerPositionOnMap(targetMapID)
    if normX and normY then
        self:SetPosition(normX, normY)
        if self.Arrow then
            local rawFacing = GetPlayerFacing and GetPlayerFacing() or nil
            if ns.SecretGuards:CanRead(rawFacing) and type(rawFacing) == "number" then
                self.Arrow:SetRotation(rawFacing)
            else
                self.Arrow:SetRotation(0)
            end
            self.Arrow:Show()
        end
    elseif self.Arrow then
        self.Arrow:Hide()
    end
end

function LiminalWebPlayerArrowPinMixin:OnAcquired()
    self.elapsedSinceUpdate = 0
    self:UpdatePlayerPosition()
    self:SetScript("OnUpdate", function(pin, elapsed)
        pin.elapsedSinceUpdate = (pin.elapsedSinceUpdate or 0) + elapsed
        if pin.elapsedSinceUpdate < UPDATE_INTERVAL_SECONDS then
            return
        end
        pin.elapsedSinceUpdate = 0
        pin:UpdatePlayerPosition()
    end)
end

function LiminalWebPlayerArrowPinMixin:OnReleased()
    self:SetScript("OnUpdate", nil)
    if self.Arrow then
        self.Arrow:Hide()
    end
    MapCanvasPinMixin.OnReleased(self)
end
