local _, ns = ...

local Inns = ns:RegisterModule("Inns")

local EK = ns.constants.EASTERN_KINGDOMS_MAP_ID
local KAL = ns.constants.KALIMDOR_MAP_ID
local ZEPHRAS = ns.constants.ZEPHRAS_ISLE_MAP_ID

Inns.list = {
    { id = "zephras_valanaar", name = "Valanaar", zoneName = "Zephras Isle", mapID = 2521, continentMapID = ZEPHRAS, x = 43.0, y = 43.2, faction = "Both", isCity = true },
    { id = "zephras_shendar", name = "Shen'dar Village", zoneName = "Zephras Isle", mapID = 2521, continentMapID = ZEPHRAS, x = 62.2, y = 72.6, faction = "Both" },

    { id = "ek_ironforge", name = "Ironforge", zoneName = "Ironforge", mapID = 1455, continentMapID = EK, parentZoneMapID = 1426, x = 18.1, y = 51.5, continentX = 48.5, continentY = 59.5, zoneX = 53.5, zoneY = 35.0, faction = "Alliance", isCity = true },
    { id = "ek_stormwind", name = "Stormwind City", zoneName = "Stormwind City", mapID = 1453, continentMapID = EK, parentZoneMapID = 1429, x = 60.4, y = 75.3, continentX = 42.3, continentY = 72.6, zoneX = 32.0, zoneY = 50.0, faction = "Alliance", isCity = true },
    { id = "ek_undercity", name = "Undercity", zoneName = "Undercity", mapID = 1458, continentMapID = EK, parentZoneMapID = 1420, x = 67.7, y = 37.9, continentX = 43.8, continentY = 33.4, zoneX = 61.5, zoneY = 67.5, faction = "Horde", isCity = true },
    { id = "ek_kharanos", name = "Kharanos", zoneName = "Dun Morogh", mapID = 1426, continentMapID = EK, x = 47.3, y = 52.4, faction = "Alliance" },
    { id = "ek_goldshire", name = "Goldshire", zoneName = "Elwynn Forest", mapID = 1429, continentMapID = EK, x = 43.6, y = 66.0, faction = "Alliance" },
    { id = "ek_brill", name = "Brill", zoneName = "Tirisfal Glades", mapID = 1420, continentMapID = EK, x = 61.7, y = 52.0, faction = "Horde" },
    { id = "ek_sentinel_hill", name = "Sentinel Hill", zoneName = "Westfall", mapID = 1436, continentMapID = EK, x = 52.9, y = 53.7, faction = "Alliance" },
    { id = "ek_thelsamar", name = "Thelsamar", zoneName = "Loch Modan", mapID = 1432, continentMapID = EK, x = 35.5, y = 48.4, faction = "Alliance" },
    { id = "ek_sepulcher", name = "The Sepulcher", zoneName = "Silverpine Forest", mapID = 1421, continentMapID = EK, x = 43.2, y = 41.3, faction = "Horde" },
    { id = "ek_lakeshire", name = "Lakeshire", zoneName = "Redridge Mountains", mapID = 1433, continentMapID = EK, x = 21.9, y = 44.8, faction = "Alliance" },
    { id = "ek_darkshire", name = "Darkshire", zoneName = "Duskwood", mapID = 1431, continentMapID = EK, x = 73.9, y = 44.4, faction = "Alliance" },
    { id = "ek_southshore", name = "Southshore", zoneName = "Hillsbrad Foothills", mapID = 1424, continentMapID = EK, x = 51.2, y = 58.9, faction = "Alliance" },
    { id = "ek_tarren_mill", name = "Tarren Mill", zoneName = "Hillsbrad Foothills", mapID = 1424, continentMapID = EK, x = 62.8, y = 19.0, faction = "Horde" },
    { id = "ek_menethil", name = "Menethil Harbor", zoneName = "Wetlands", mapID = 1437, continentMapID = EK, x = 10.7, y = 61.0, faction = "Alliance" },
    { id = "ek_dalaran_west", name = "Dalaran", zoneName = "Alterac Mountains", mapID = 1416, continentMapID = EK, x = 11.7, y = 66.3, faction = "Both", isCity = true },
    { id = "ek_dalaran_east", name = "Dalaran (Enclave)", zoneName = "Alterac Mountains", mapID = 1416, continentMapID = EK, x = 18.1, y = 66.3, faction = "Alliance", isCity = true },
    { id = "ek_hammerfall", name = "Hammerfall", zoneName = "Arathi Highlands", mapID = 1417, continentMapID = EK, x = 73.8, y = 32.5, faction = "Horde" },
    { id = "ek_booty_bay", name = "Booty Bay", zoneName = "Stranglethorn Vale", mapID = 1434, continentMapID = EK, x = 27.0, y = 77.3, faction = "Both" },
    { id = "ek_gromgol", name = "Grom'gol Base Camp", zoneName = "Stranglethorn Vale", mapID = 1434, continentMapID = EK, x = 31.5, y = 29.8, faction = "Horde" },
    { id = "ek_kargath", name = "Kargath", zoneName = "Badlands", mapID = 1418, continentMapID = EK, x = 2.8, y = 45.9, faction = "Horde" },
    { id = "ek_rogmar", name = "Rog'mar", zoneName = "Riverglades", mapID = 2548, continentMapID = EK, x = 58.0, y = 45.1, faction = "Horde" },
    { id = "ek_farholde", name = "Farholde Keep", zoneName = "Riverglades", mapID = 2548, continentMapID = EK, x = 64.6, y = 84.2, faction = "Alliance" },
    { id = "ek_powderfuse", name = "Powderfuse Port", zoneName = "Riverglades", mapID = 2548, continentMapID = EK, x = 78.8, y = 54.0, faction = "Both" },
    { id = "ek_stonard", name = "Stonard", zoneName = "Swamp of Sorrows", mapID = 1435, continentMapID = EK, x = 45.2, y = 56.7, faction = "Horde" },
    { id = "ek_aerie_peak", name = "Aerie Peak", zoneName = "The Hinterlands", mapID = 1425, continentMapID = EK, x = 14.2, y = 41.6, faction = "Alliance" },
    { id = "ek_revantusk", name = "Revantusk Village", zoneName = "The Hinterlands", mapID = 1425, continentMapID = EK, x = 78.1, y = 81.4, faction = "Horde" },
    { id = "ek_lights_hope", name = "Light's Hope Chapel", zoneName = "Eastern Plaguelands", mapID = 1423, continentMapID = EK, x = 71.8, y = 48.5, faction = "Both" },

    { id = "kal_darnassus", name = "Darnassus", zoneName = "Darnassus", mapID = 1457, continentMapID = KAL, parentZoneMapID = 1438, x = 67.4, y = 15.7, continentX = 43.3, continentY = 16.5, zoneX = 33.5, zoneY = 56.0, faction = "Alliance", isCity = true },
    { id = "kal_orgrimmar", name = "Orgrimmar", zoneName = "Orgrimmar", mapID = 1454, continentMapID = KAL, parentZoneMapID = 1411, x = 54.1, y = 68.4, continentX = 59.8, continentY = 42.1, zoneX = 46.0, zoneY = 12.0, faction = "Horde", isCity = true },
    { id = "kal_thunder_bluff", name = "Thunder Bluff", zoneName = "Thunder Bluff", mapID = 1456, continentMapID = KAL, parentZoneMapID = 1412, x = 45.8, y = 64.7, continentX = 45.9, continentY = 56.4, zoneX = 37.5, zoneY = 30.0, faction = "Horde", isCity = true },
    { id = "kal_razor_hill", name = "Razor Hill", zoneName = "Durotar", mapID = 1411, continentMapID = KAL, x = 51.5, y = 41.6, faction = "Horde" },
    { id = "kal_bloodhoof", name = "Bloodhoof Village", zoneName = "Mulgore", mapID = 1412, continentMapID = KAL, x = 45.9, y = 64.2, faction = "Horde" },
    { id = "kal_dolanaar", name = "Dolanaar", zoneName = "Teldrassil", mapID = 1438, continentMapID = KAL, x = 55.6, y = 59.8, faction = "Alliance" },
    { id = "kal_taurajo", name = "Camp Taurajo", zoneName = "The Barrens", mapID = 1413, continentMapID = KAL, x = 45.6, y = 59.0, faction = "Horde" },
    { id = "kal_crossroads", name = "The Crossroads", zoneName = "The Barrens", mapID = 1413, continentMapID = KAL, x = 52.0, y = 29.9, faction = "Horde" },
    { id = "kal_ratchet", name = "Ratchet", zoneName = "The Barrens", mapID = 1413, continentMapID = KAL, x = 62.0, y = 39.4, faction = "Both" },
    { id = "kal_auberdine", name = "Auberdine", zoneName = "Darkshore", mapID = 1439, continentMapID = KAL, x = 37.0, y = 44.1, faction = "Alliance" },
    { id = "kal_stonetalon_peak", name = "Stonetalon Peak", zoneName = "Stonetalon Mountains", mapID = 1442, continentMapID = KAL, x = 35.8, y = 5.7, faction = "Alliance" },
    { id = "kal_sun_rock", name = "Sun Rock Retreat", zoneName = "Stonetalon Mountains", mapID = 1442, continentMapID = KAL, x = 47.5, y = 62.1, faction = "Horde" },
    { id = "kal_astranaar", name = "Astranaar", zoneName = "Ashenvale", mapID = 1440, continentMapID = KAL, x = 37.0, y = 49.2, faction = "Alliance" },
    { id = "kal_splintertree", name = "Splintertree Post", zoneName = "Ashenvale", mapID = 1440, continentMapID = KAL, x = 74.0, y = 60.6, faction = "Horde" },
    { id = "kal_freewind", name = "Freewind Post", zoneName = "Thousand Needles", mapID = 1441, continentMapID = KAL, x = 46.1, y = 51.5, faction = "Horde" },
    { id = "kal_shadowprey", name = "Shadowprey Village", zoneName = "Desolace", mapID = 1443, continentMapID = KAL, x = 24.1, y = 68.2, faction = "Horde" },
    { id = "kal_nijels_point", name = "Nijel's Point", zoneName = "Desolace", mapID = 1443, continentMapID = KAL, x = 66.3, y = 6.5, faction = "Alliance" },
    { id = "kal_theramore", name = "Theramore Isle", zoneName = "Dustwallow Marsh", mapID = 1445, continentMapID = KAL, x = 66.6, y = 45.2, faction = "Alliance" },
    { id = "kal_gadgetzan", name = "Gadgetzan", zoneName = "Tanaris", mapID = 1446, continentMapID = KAL, x = 52.5, y = 27.9, faction = "Both" },
    { id = "kal_feathermoon", name = "Feathermoon Stronghold", zoneName = "Feralas", mapID = 1444, continentMapID = KAL, x = 31.0, y = 43.5, faction = "Alliance" },
    { id = "kal_mojache", name = "Camp Mojache", zoneName = "Feralas", mapID = 1444, continentMapID = KAL, x = 74.8, y = 45.2, faction = "Horde" },
    { id = "kal_shendralas", name = "Shen'dralas", zoneName = "Shen'dralas", mapID = 2652, continentMapID = KAL, x = 42.8, y = 70.5, faction = "Both" },
    { id = "kal_talrendis", name = "Talrendis Point", zoneName = "Azshara", mapID = 1447, continentMapID = KAL, x = 11.8, y = 76.5, faction = "Alliance" },
    { id = "kal_mournings_rest", name = "Mourning's Rest", zoneName = "Mount Hyjal", mapID = 2482, continentMapID = KAL, x = 12.8, y = 52.4, faction = "Horde" },
    { id = "kal_cradle_west", name = "Cradle of Tranquility", zoneName = "Mount Hyjal", mapID = 2482, continentMapID = KAL, x = 15.6, y = 50.4, faction = "Alliance" },
    { id = "kal_cradle_east", name = "Cradle of Tranquility (East)", zoneName = "Mount Hyjal", mapID = 2482, continentMapID = KAL, x = 70.8, y = 51.5, faction = "Alliance" },
    { id = "kal_cenarion_hold", name = "Cenarion Hold", zoneName = "Silithus", mapID = 1451, continentMapID = KAL, x = 51.9, y = 39.2, faction = "Both" },
    { id = "kal_everlook", name = "Everlook", zoneName = "Winterspring", mapID = 1452, continentMapID = KAL, x = 61.4, y = 38.8, faction = "Both" },
}

local projectionCache = {}
local cityAreaLookup = nil
local innsByID = nil

local function GetCityAreaLookup()
    if cityAreaLookup then
        return cityAreaLookup
    end
    cityAreaLookup = {}
    for _, inn in ipairs(Inns.list) do
        if inn.isCity and type(inn.name) == "string" and inn.name ~= "" then
            cityAreaLookup[inn.name:lower()] = true
        end
    end
    return cityAreaLookup
end

local function GetInnsByID()
    if innsByID then
        return innsByID
    end
    innsByID = {}
    for _, inn in ipairs(Inns.list) do
        if inn.id then
            innsByID[inn.id] = inn
        end
    end
    return innsByID
end

function Inns:GetInnByID(innID)
    if type(innID) ~= "string" or innID == "" then
        return nil
    end
    return GetInnsByID()[innID]
end

function Inns:IsCityArea(areaName)
    if type(areaName) ~= "string" or areaName == "" then
        return false
    end
    return GetCityAreaLookup()[areaName:lower()] == true
end

local function IsFactionVisible(innFaction, hideOpposing)
    if not hideOpposing or innFaction == "Both" then
        return true
    end
    local playerFaction = UnitFactionGroup("player")
    if not playerFaction then
        return true
    end
    return innFaction == playerFaction
end

local function ProjectToTargetMap(inn, targetMapID)
    if inn.mapID == targetMapID then
        return inn.x / 100, inn.y / 100
    end

    local cacheKey = tostring(targetMapID) .. ":" .. inn.id
    local cached = projectionCache[cacheKey]
    if cached then
        if cached.failed then
            return nil, nil
        end
        return cached.x, cached.y
    end

    if C_Map and C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos then
        local sourceVector = CreateVector2D(inn.x / 100, inn.y / 100)
        local continentID, worldPosition = C_Map.GetWorldPosFromMapPos(inn.mapID, sourceVector)
        if continentID and worldPosition then
            local _, projectedPos = C_Map.GetMapPosFromWorldPos(continentID, worldPosition, targetMapID)
            if projectedPos and projectedPos.x and projectedPos.y then
                if projectedPos.x >= 0 and projectedPos.x <= 1 and projectedPos.y >= 0 and projectedPos.y <= 1 then
                    projectionCache[cacheKey] = { x = projectedPos.x, y = projectedPos.y }
                    return projectedPos.x, projectedPos.y
                end
            end
        end
    end

    if targetMapID == inn.parentZoneMapID and inn.zoneX and inn.zoneY then
        local fallbackX = inn.zoneX / 100
        local fallbackY = inn.zoneY / 100
        projectionCache[cacheKey] = { x = fallbackX, y = fallbackY }
        return fallbackX, fallbackY
    end

    if targetMapID == inn.continentMapID and inn.continentX and inn.continentY then
        local fallbackX = inn.continentX / 100
        local fallbackY = inn.continentY / 100
        projectionCache[cacheKey] = { x = fallbackX, y = fallbackY }
        return fallbackX, fallbackY
    end

    projectionCache[cacheKey] = { failed = true }
    return nil, nil
end

function Inns:IsWorldOrCosmicMap(mapID)
    if not mapID then
        return true
    end
    if mapID == ns.constants.WORLD_MAP_ID or mapID == ns.constants.COSMIC_MAP_ID then
        return true
    end
    if C_Map and C_Map.GetMapInfo then
        local info = C_Map.GetMapInfo(mapID)
        if info and Enum and Enum.UIMapType then
            if info.mapType == Enum.UIMapType.World or info.mapType == Enum.UIMapType.Cosmic then
                return true
            end
        end
    end
    return false
end

function Inns:GetInnsForMap(targetMapID, hideOpposing)
    local results = {}
    if self:IsWorldOrCosmicMap(targetMapID) then
        return results
    end

    local descendantMaps = { [targetMapID] = true }
    if C_Map and C_Map.GetMapChildrenInfo then
        local children = C_Map.GetMapChildrenInfo(targetMapID, nil, true)
        if children then
            for _, childInfo in ipairs(children) do
                if childInfo.mapID then
                    descendantMaps[childInfo.mapID] = true
                end
            end
        end
    end

    for _, inn in ipairs(self.list) do
        if IsFactionVisible(inn.faction, hideOpposing) then
            local belongsToMap = descendantMaps[inn.mapID]
                or inn.continentMapID == targetMapID
                or inn.parentZoneMapID == targetMapID
            if belongsToMap then
                local normX, normY = ProjectToTargetMap(inn, targetMapID)
                if normX and normY then
                    table.insert(results, {
                        inn = inn,
                        x = normX,
                        y = normY,
                    })
                end
            end
        end
    end

    return results
end
