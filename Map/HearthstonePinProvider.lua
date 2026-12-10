local _, ns = ...

local HearthstonePinProvider = ns:RegisterModule("HearthstonePinProvider")

function HearthstonePinProvider:Create()
    local provider = CreateFromMixins(MapCanvasDataProviderMixin)

    function provider:RemoveAllData()
        self:GetMap():RemoveAllPinsByTemplate("LiminalWebHearthstonePinTemplate")
    end

    function provider:RefreshAllData()
        self:RemoveAllData()
        local mapCanvas = self:GetMap()
        if not mapCanvas then
            return
        end
        local mapID = mapCanvas:GetMapID()
        if not mapID then
            return
        end

        local hideOpposing = ns.Database:Get("hideOpposingFactionInns")
        local entries = ns.Inns:GetInnsForMap(mapID, hideOpposing)
        for _, entry in ipairs(entries) do
            mapCanvas:AcquirePin("LiminalWebHearthstonePinTemplate", entry.inn, entry.x, entry.y)
        end
    end

    return provider
end
