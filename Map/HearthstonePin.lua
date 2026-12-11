local _, ns = ...

if not MapCanvasPinMixin then
    ns:EnsureBlizzardAddonLoaded("Blizzard_MapCanvas")
end

LiminalWebHearthstonePinMixin = CreateFromMixins(MapCanvasPinMixin)

local FACTION_RING_COLORS = {
    Alliance = { 0.25, 0.55, 0.95, 0.95 },
    Horde = { 0.85, 0.22, 0.22, 0.95 },
    Both = { 0.95, 0.78, 0.25, 0.95 },
}

local function ApplyPinAppearance(pin, innData)
    local isCity = innData and innData.isCity == true
    if isCity then
        pin:SetSize(25, 25)
        if pin.Icon then
            pin.Icon:SetSize(19, 19)
            if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(ns.constants.CITY_PIN_ATLAS) then
                pin.Icon:SetAtlas(ns.constants.CITY_PIN_ATLAS, false)
                if pin.Background then
                    pin.Background:SetSize(20, 20)
                    pin.Background:Show()
                end
            else
                pin.Icon:SetTexture(ns.constants.CITY_ICON_FALLBACK)
                pin.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                if pin.Background then
                    pin.Background:Hide()
                end
            end
        end
        if pin.IconMask then
            pin.IconMask:SetSize(19, 19)
        end
        if pin.Border then
            pin.Border:SetSize(42, 42)
            pin.Border:ClearAllPoints()
            pin.Border:SetPoint("CENTER", pin, "CENTER", 8, -8)
        end
        if pin.Highlight then
            pin.Highlight:SetSize(27, 27)
        end
    else
        pin:SetSize(22, 22)
        if pin.Background then
            pin.Background:Hide()
        end
        if pin.Icon then
            pin.Icon:SetSize(16, 16)
            pin.Icon:SetTexture(ns.constants.HEARTHSTONE_TEXTURE)
            pin.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        if pin.IconMask then
            pin.IconMask:SetSize(16, 16)
        end
        if pin.Border then
            pin.Border:SetSize(36, 36)
            pin.Border:ClearAllPoints()
            pin.Border:SetPoint("CENTER", pin, "CENTER", 7, -7)
        end
        if pin.Highlight then
            pin.Highlight:SetSize(24, 24)
        end
    end
end

local function DisablePinPassThrough(pin)
    if pin.SetPassThroughButtons then
        pin:SetPassThroughButtons()
    end
end

function LiminalWebHearthstonePinMixin:OnLoad()
    self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
    self:SetScalingLimits(1, 0.85, 1.35)
    DisablePinPassThrough(self)
    ApplyPinAppearance(self, nil)
end

function LiminalWebHearthstonePinMixin:OnAcquired(innData, normalizedX, normalizedY)
    self.innData = innData
    self:SetPosition(normalizedX, normalizedY)
    DisablePinPassThrough(self)
    self:SetScript("OnMouseDown", self.OnMouseDown)
    self:SetScript("OnMouseUp", self.OnMouseUp)
    ApplyPinAppearance(self, innData)

    local ringColor = FACTION_RING_COLORS[innData.faction] or FACTION_RING_COLORS.Both
    if self.Border then
        self.Border:SetVertexColor(ringColor[1], ringColor[2], ringColor[3], ringColor[4])
    end
end

function LiminalWebHearthstonePinMixin:OnReleased()
    local mapCanvas = self:GetMap()
    if mapCanvas and mapCanvas.ClearHoveredPin then
        mapCanvas:ClearHoveredPin(self)
    end
    MapCanvasPinMixin.OnReleased(self)
    self.innData = nil
    if GameTooltip:GetOwner() == self then
        GameTooltip:Hide()
    end
end

function LiminalWebHearthstonePinMixin:PopulateTooltip()
    if not self.innData then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.innData.name, 1, 0.82, 0)
    if self.innData.zoneName and self.innData.zoneName ~= self.innData.name then
        GameTooltip:AddLine(self.innData.zoneName, 0.9, 0.9, 0.9)
    end
    local factionLabel = self.innData.faction == "Both" and "Neutral" or self.innData.faction
    if self.innData.isCity then
        GameTooltip:AddLine(factionLabel .. " City", 0.55, 0.82, 1.0)
    else
        GameTooltip:AddLine(factionLabel, 0.7, 0.7, 0.7)
    end
    local targetLabel = ns.Database:Get("magesOnly") and "Mages" or "players"
    GameTooltip:AddLine("Left-click to view online " .. targetLabel, 0.2, 1, 0.2)
    if ns.Database and ns.Database:IsFavoriteInn(self.innData.id) then
        GameTooltip:AddLine("Right-click to remove favorite", 1, 0.82, 0)
    else
        GameTooltip:AddLine("Right-click to favorite", 1, 0.82, 0)
    end
    GameTooltip:Show()
end

function LiminalWebHearthstonePinMixin:OnMouseEnter()
    if not self.innData then
        return
    end
    DisablePinPassThrough(self)
    local mapCanvas = self:GetMap()
    if mapCanvas and mapCanvas.SetHoveredPin then
        mapCanvas:SetHoveredPin(self)
    end
    if self.Highlight then
        self.Highlight:Show()
    end
    self:PopulateTooltip()
end

function LiminalWebHearthstonePinMixin:OnMouseLeave()
    local mapCanvas = self:GetMap()
    if mapCanvas and mapCanvas.ClearHoveredPin then
        mapCanvas:ClearHoveredPin(self)
    end
    if self.Highlight then
        self.Highlight:Hide()
    end
    if GameTooltip:GetOwner() == self then
        GameTooltip:Hide()
    end
end

function LiminalWebHearthstonePinMixin:OnMouseDownOnMouseDown(button)
    if buttonbutton == "RightButton"== "RightButton" then
        return
    end
    if MapCanvasPinMixin.OnMouseDown then
        MapCanvasPinMixin.OnMouseDown(self, button)
    end
end

function LiminalWebHearthstonePinMixin:OnMouseUp(button, upInside)
    if button == "RightButton" then
        if upInside and self.innData then
            ns.Database:ToggleFavoriteInn(self.innData.id)
            if GameTooltip:GetOwner() == self then
                self:PopulateTooltip()
            end
        end
        return
    end
    if MapCanvasPinMixin.OnMouseUp then
        MapCanvasPinMixin.OnMouseUp(self, button, upInside)
    end
end

function LiminalWebHearthstonePinMixin:OnMouseClickAction(button)
    if button == "LeftButton" and self.innData then
    if MapCanvasPinMixin.OnMouseDown then
        MapCanvasPinMixin.OnMouseDown(self, button)
    end
end

function LiminalWebHearthstonePinMixin:OnMouseUp(button, upInside)
    if button == "RightButton" then
        if upInside and self.innData then
            ns.Database:ToggleFavoriteInn(self.innData.id)
            if GameTooltip:GetOwner() == self then
                self:PopulateTooltip()
            end
        end
        return
    end
    if MapCanvasPinMixin.OnMouseUp then
        MapCanvasPinMixin.OnMouseUp(self, button, upInside)
    end
end

function LiminalWebHearthstonePinMixin:OnMouseClickAction(button)
    if button == "LeftButton" and self.innData then
        ns.WindowStateMachine:OpenPlayerList(self, self.innData)
        ns.DiscoveryManager:QueryInn(self.innData, false)
    end
end
