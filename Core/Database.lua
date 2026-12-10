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
    magesOnly = true,
    hideOpposingFactionInns = true,
    showStatusBadges = true,
    showMinimapButton = true,
    hostOnSharedNetwork = false,
    minimapAngle = 220,
    defaultMapMode = Database.DefaultMapMode.REMEMBER_LAST,
    lastMapID = ns.constants.WORLD_MAP_ID,
    windowPosition = nil,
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
                target[key] = {}
            end
            ApplyDefaults(target[key], defaultValue)
        elseif target[key] == nil then
            target[key] = defaultValue
        end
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
    for listener in pairs(changeListeners) do
        listener(key, value, previousValue)
    end
end

function Database:ResetDefaults()
    if not self.profile then
        return
    end
    local fresh = CopyTable(DEFAULTS)
    for key in pairs(self.profile) do
        self.profile[key] = nil
    end
    for key, value in pairs(fresh) do
        self.profile[key] = value
    end
    for listener in pairs(changeListeners) do
        listener("*", nil, nil)
    end
end

function Database:RegisterChangeListener(listener)
    changeListeners[listener] = true
end

function Database:GetDefaults()
    return DEFAULTS
end
