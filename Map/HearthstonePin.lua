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

function LiminalWebHearthstonePinMixin:OnLoad()
    self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
    self:SetScalingLimits(1, 0.85, 1.35)
    self:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    self:SetSize(22, 22)

    if self.Icon then
        self.Icon:SetTexture(ns.constants.HEARTHSTONE_TEXTURE)
        self.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end

function LiminalWebHearthstonePinMixin:OnAcquired(innData, normalizedX, normalizedY)
    self.innData = innData
    self:SetPosition(normalizedX, normalizedY)

    local ringColor = FACTION_RING_COLORS[innData.faction] or FACTION_RING_COLORS.Both
    if self.Border then
        self.Border:SetVertexColor(ringColor[1], ringColor[2], ringColor[3], ringColor[4])
    end
end

function LiminalWebHearthstonePinMixin:OnReleased()
    self.innData = nil
    if GameTooltip:GetOwner() == self then
        GameTooltip:Hide()
    end
end

function LiminalWebHearthstonePinMixin:OnMouseEnter()
    if not self.innData then
        return
    end
    if self.Highlight then
        self.Highlight:Show()
    end

    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.innData.name, 1, 0.82, 0)
    if self.innData.zoneName and self.innData.zoneName ~= self.innData.name then
        GameTooltip:AddLine(self.innData.zoneName, 0.9, 0.9, 0.9)
    end
    local factionLabel = self.innData.faction == "Both" and "Neutral" or self.innData.faction
    GameTooltip:AddLine(factionLabel, 0.7, 0.7, 0.7)
    local targetLabel = ns.Database:Get("magesOnly") and "Mages" or "players"
    GameTooltip:AddLine("Left-click to view online " .. targetLabel, 0.2, 1, 0.2)
    GameTooltip:Show()
end

function LiminalWebHearthstonePinMixin:OnMouseLeave()
    if self.Highlight then
        self.Highlight:Hide()
    end
    if GameTooltip:GetOwner() == self then
        GameTooltip:Hide()
    end
end

function LiminalWebHearthstonePinMixin:OnPinClick(button)
    if button == "RightButton" then
        local mapCanvas = self:GetMap()
        if mapCanvas and mapCanvas.NavigateUp then
            mapCanvas:NavigateUp()
        end
        return
    end

    if button == "LeftButton" and self.innData then
        ns.WindowStateMachine:OpenPlayerList(self, self.innData)
        ns.DiscoveryManager:QueryInn(self.innData, false)
    end
end
