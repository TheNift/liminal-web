local addonName, ns = ...

BINDING_HEADER_LIMINALWEB = "Liminal Web"
BINDING_NAME_LIMINALWEB_TOGGLE = "Toggle Liminal Web"

ns.addonName = addonName
ns.modules = {}
ns.moduleOrder = {}
ns.constants = {
    SCROLL_ITEM_ID = 213548,
    WORLD_MAP_ID = 947,
    COSMIC_MAP_ID = 946,
    EASTERN_KINGDOMS_MAP_ID = 1415,
    KALIMDOR_MAP_ID = 1414,
    ZEPHRAS_ISLE_MAP_ID = 2521,
    HEARTHSTONE_TEXTURE = "Interface\\Icons\\INV_Misc_Rune_01",
    CITY_PIN_ATLAS = "poi-majorcity",
    CITY_ICON_FALLBACK = "Interface\\Icons\\INV_Crown_01",
    SETTINGS_ICON_FALLBACK = "Interface\\Buttons\\UI-OptionsButton",
    MAX_CHAT_LENGTH = 255,
    MAX_WHO_RESULTS = 50,
    WHO_THROTTLE_SECONDS = 6,
    WHO_TIMEOUT_SECONDS = 10,
    WHO_CACHE_TTL_SECONDS = 45,
    INVITE_FALLBACK_TIMEOUT_SECONDS = 2.5,
    BINDING_COMMAND = "LIMINALWEB_TOGGLE",
    ADDON_COMM_PREFIX = "LIMINALWEB",
    ADDON_COMM_VERSION = "1",
    RESTING_STATUS_TTL_SECONDS = 60,
    GUILD_RESTING_TTL_SECONDS = 180,
    RESTING_PROBE_COOLDOWN_SECONDS = 30,
    RESTING_WHISPER_BURST = 8,
    RESTING_WHISPER_RATE_PER_SECOND = 0.85,
    RESTING_REPLY_COOLDOWN_SECONDS = 5,
    RESTING_NOT_FOUND_SUPPRESS_SECONDS = 5,
    RESTING_UI_REFRESH_DEBOUNCE_SECONDS = 0.15,
    ARRANGED_CONTACT_TTL_SECONDS = 300,
    SCROLL_CAST_TIMEOUT_SECONDS = 15,
    TAXI_ARRIVAL_DEDUPE_SECONDS = 120,
    TAXI_PARTY_ARRIVAL_WINDOW_SECONDS = 180,
}

function ns:EnsureBlizzardAddonLoaded(targetAddonName)
    if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.LoadAddOn then
        if not C_AddOns.IsAddOnLoaded(targetAddonName) then
            C_AddOns.LoadAddOn(targetAddonName)
        end
    elseif IsAddOnLoaded and LoadAddOn then
        if not IsAddOnLoaded(targetAddonName) then
            LoadAddOn(targetAddonName)
        end
    end
end

function ns:RegisterModule(moduleName, moduleTable)
    local target = moduleTable or {}
    if not self.modules[moduleName] then
        table.insert(self.moduleOrder, moduleName)
    end
    self.modules[moduleName] = target
    self[moduleName] = target
    return target
end

function ns:GetModule(moduleName)
    return self.modules[moduleName]
end

function ns:NormalizePlayerName(rawName)
    if type(rawName) ~= "string" then
        return ""
    end
    local shortName = rawName:match("^([^%-]+)")
    return (shortName or rawName):lower()
end

function ns:BuildTeleportMacroText(unitToken)
    return string.format(
        "/target [@%s,exists] %s\n/use [@%s,exists] item:%d",
        unitToken,
        unitToken,
        unitToken,
        self.constants.SCROLL_ITEM_ID
    )
end
