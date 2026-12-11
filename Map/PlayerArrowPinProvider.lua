local _, ns = ...

local PlayerArrowPinProvider = ns:RegisterModule("PlayerArrowPinProvider")

function PlayerArrowPinProvider:Create()
    local provider = CreateFromMixins(MapCanvasDataProviderMixin)

    function provider:RemoveAllData()
        self:GetMap():RemoveAllPinsByTemplate("LiminalWebPlayerArrowPinTemplate")
    end

    function provider:RefreshAllData()
        self:RemoveAllData()
        local mapCanvas = self:GetMap()
        if not mapCanvas or not mapCanvas:GetMapID() then
            return
        end
        mapCanvas:AcquirePin("LiminalWebPlayerArrowPinTemplate")
    end

    return provider
end
