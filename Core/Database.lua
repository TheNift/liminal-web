local _, ns = ...

local Database = ns:RegisterModule("Database")

Database.DefaultMapMode = {
    REMEMBER_LAST = "REMEMBER_LAST",
    WORLD = "WORLD",
    CURRENT_CONTINENT = "CURRENT_CONTINENT",
}

local DEFAULTS = {
    schemaVersion = 1,
    presetWhisper = "Hey! Any chance I could grab a quick party invite to Scroll of Liminal Passage to {inn}?",
    autoThankYouEnabled = true,
    autoThankYouMessage = "Thank you!",
    magesOnly = true,
    hideOpposingFactionInns = true,
    showStatusBadges = true,
    showMinimapButton = true,
    showContinentShortcuts = true,
    showFavoritesPanel = false,
    hostOnSharedNetwork = true,
    minimapAngle = 220,
    defaultMapMode = Database.DefaultMapMode.REMEMBER_LAST,
    lastMapID = ns.constants.WORLD_MAP_ID,
    windowPosition = nil,
    quickTeleportPosition = nil,
    favoriteInnIDs = {},
    taxiScore = 0,
}

local changeListeners = {}

local function CopyTable(source)
    local copy = {}
    for key, value in pairs(source) do
        if type(value) == "table" then
            copy[key] = CopyTable(value)
        else
            copy[key] = value
        end
    end
    return copy
end

local function ApplyDefaults(target, defaults)
    for key, defaultValue in pairs(defaults) do
        if type(defaultValue) == "table" then
            if type(target[key]) ~= "table" then
                target[key] = CopyTable(defaultValue)
            else
                ApplyDefaults(target[key], defaultValue)
            end
        elseif target[key] == nil then
            target[key] = defaultValue
        end
    end
end

local function NotifyListeners(key, value, previousValue)
    for listener in pairs(changeListeners) do
        listener(key, value, previousValue)
    end
end

function Database:Load()
    if type(LiminalWebDB) ~= "table" then
        LiminalWebDB = {}
    end
    LiminalWebDB.excludeSelf = nil
    ApplyDefaults(LiminalWebDB, DEFAULTS)
    self.profile = LiminalWebDB
end

function Database:Get(key)
    if not self.profile then
        return DEFAULTS[key]
    end
    return self.profile[key]
end

function Database:Set(key, value)
    if not self.profile then
        return
    end
    if ns.SecretGuards:IsSecret(value) then
        return
    end
    local previousValue = self.profile[key]
    if previousValue == value then
        return
    end
    self.profile[key] = value
    NotifyListeners(key, value, previousValue)
end

function Database:GetFavoriteInnIDs()
    local list = self:Get("favoriteInnIDs")
    if type(list) ~= "table" then
        return {}
    end
    return list
end

function Database:FindFavoriteInnIndex(innID)
    if type(innID) ~= "string" or innID == "" then
        return nil
    end
    local list = self:GetFavoriteInnIDs()
    for index, storedID in ipairs(list) do
        if storedID == innID then
            return index
        end
    end
    return nil
end

function Database:IsFavoriteInn(innID)
    return self:FindFavoriteInnIndex(innID) ~= nil
end

function Database:AddFavoriteInn(innID)
    if not self.profile or type(innID) ~= "string" or innID == "" then
        return false
    end
    if self:IsFavoriteInn(innID) then
        return false
    end
    local updated = CopyTable(self:GetFavoriteInnIDs())
    table.insert(updated, innID)
    self:Set("favoriteInnIDs", updated)
    return true
end

function Database:RemoveFavoriteInn(innID)
    if not self.profile or type(innID) ~= "string" or innID == "" then
        return false
    end
    local index = self:FindFavoriteInnIndex(innID)
    if not index then
        return false
    end
    local updated = CopyTable(self:GetFavoriteInnIDs())
    table.remove(updated, index)
    self:Set("favoriteInnIDs", updated)
    return true
end

function Database:ToggleFavoriteInn(innID)
    if self:IsFavoriteInn(innID) then
        self:RemoveFavoriteInn(innID)
        return false
    end
    self:AddFavoriteInn(innID)
    return true
end

function Database:MoveFavoriteInn(fromIndex, toIndex)
    if not self.profile then
        return false
    end
    local current = self:GetFavoriteInnIDs()
    local count = #current
    if count < 2 or fromIndex < 1 or fromIndex > count or toIndex < 1 or toIndex > count or fromIndex == toIndex then
        return false
    end
    local updated = CopyTable(current)
    local movedID = table.remove(updated, fromIndex)
    table.insert(updated, toIndex, movedID)
    self:Set("favoriteInnIDs", updated)
    return true
end

function Database:GetTaxiScore()
    local value = self:Get("taxiScore")
    if type(value) ~= "number" or value < 0 then
        return 0
    end
    return math.floor(value)
end

function Database:IncrementTaxiScore()
    local nextScore = self:GetTaxiScore() + 1
    self:Set("taxiScore", nextScore)
    return nextScore
end

function Database:ResetDefaults()
    if not self.profile then
        return
    end
    local preservedTaxiScore = self:GetTaxiScore()
    local preservedFavorites = CopyTable(self:GetFavoriteInnIDs())
    local fresh = CopyTable(DEFAULTS)
    fresh.taxiScore = preservedTaxiScore
    fresh.favoriteInnIDs = preservedFavorites
    for key in pairs(self.profile) do
        self.profile[key] = nil
    end
    for key, value in pairs(fresh) do
        self.profile[key] = value
    end
    NotifyListeners("*", nil, nil)
end

function Database:RegisterChangeListener(listener)
    changeListeners[listener] = true
end

function Database:GetDefaults()
    return DEFAULTS
end
