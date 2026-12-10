local addonName, ns = ...

local Events = ns:RegisterModule("Events")

local LifecycleState = {
    BOOTING = "BOOTING",
    INITIALIZED = "INITIALIZED",
    ACTIVE = "ACTIVE",
}

Events.LifecycleState = LifecycleState
Events.state = LifecycleState.BOOTING

local eventFrame = CreateFrame("Frame")
local listeners = {}

local function TransitionLifecycle(nextState)
    Events.state = nextState
    for _, moduleName in ipairs(ns.moduleOrder) do
        local moduleInstance = ns.modules[moduleName]
        if moduleInstance then
            if nextState == LifecycleState.INITIALIZED and type(moduleInstance.OnInitialize) == "function" then
                moduleInstance:OnInitialize()
            elseif nextState == LifecycleState.ACTIVE and type(moduleInstance.OnEnable) == "function" then
                moduleInstance:OnEnable()
            end
        end
    end
end

function Events:RegisterEvent(eventName, handler)
    if not listeners[eventName] then
        listeners[eventName] = {}
        eventFrame:RegisterEvent(eventName)
    end
    listeners[eventName][handler] = true
end

function Events:UnregisterEvent(eventName, handler)
    local bucket = listeners[eventName]
    if not bucket then
        return
    end
    bucket[handler] = nil
    if not next(bucket) then
        listeners[eventName] = nil
        eventFrame:UnregisterEvent(eventName)
    end
end

eventFrame:SetScript("OnEvent", function(_, eventName, ...)
    if eventName == "ADDON_LOADED" then
        local loadedAddonName = ...
        if loadedAddonName == addonName and Events.state == LifecycleState.BOOTING then
            ns.Database:Load()
            TransitionLifecycle(LifecycleState.INITIALIZED)
            eventFrame:UnregisterEvent("ADDON_LOADED")
        end
        return
    end

    if eventName == "PLAYER_LOGIN" then
        if Events.state == LifecycleState.INITIALIZED then
            TransitionLifecycle(LifecycleState.ACTIVE)
            eventFrame:UnregisterEvent("PLAYER_LOGIN")
        end
        return
    end

    local bucket = listeners[eventName]
    if not bucket then
        return
    end
    for handler in pairs(bucket) do
        handler(eventName, ...)
    end
end)

eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
