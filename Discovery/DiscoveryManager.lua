local _, ns = ...

local DiscoveryManager = ns:RegisterModule("DiscoveryManager")

DiscoveryManager.providers = {}
DiscoveryManager.primaryProvider = nil

function DiscoveryManager:RegisterProvider(provider, isPrimary)
    if not provider or not provider.id then
        return
    end
    self.providers[provider.id] = provider
    if isPrimary or not self.primaryProvider then
        self.primaryProvider = provider
    end
end

function DiscoveryManager:GetCurrentOptions(forceRefresh)
    return {
        magesOnly = ns.Database:Get("magesOnly"),
        excludeSelf = ns.Database:Get("excludeSelf"),
        forceRefresh = forceRefresh == true,
    }
end

function DiscoveryManager:GetCooldownRemaining()
    if not self.primaryProvider or not self.primaryProvider.GetCooldownRemaining then
        return 0
    end
    return self.primaryProvider:GetCooldownRemaining()
end

function DiscoveryManager:CancelActiveQuery()
    if self.primaryProvider and self.primaryProvider.CancelActiveQuery then
        self.primaryProvider:CancelActiveQuery()
    end
    ns.QueryStateMachine:Reset()
end

function DiscoveryManager:QueryInn(innData, forceRefresh)
    if not innData or not self.primaryProvider then
        return
    end

    local options = self:GetCurrentOptions(forceRefresh)
    local QueryState = ns.QueryStateMachine.QueryState

    ns.QueryStateMachine:Transition(QueryState.QUERYING, {
        innData = innData,
        players = {},
        fromCache = false,
        isCapped = false,
        cooldownRemaining = 0,
    })

    self.primaryProvider:Query(innData, options, {
        onSuccess = function(players, fromCache, isCapped)
            ns.QueryStateMachine:Transition(QueryState.READY, {
                innData = innData,
                players = players,
                fromCache = fromCache,
                isCapped = isCapped == true,
                cooldownRemaining = 0,
            })
        end,
        onThrottled = function(remainingSeconds, fallbackPlayers, isCapped)
            ns.QueryStateMachine:Transition(QueryState.THROTTLED, {
                innData = innData,
                players = fallbackPlayers,
                fromCache = #fallbackPlayers > 0,
                isCapped = isCapped == true,
                cooldownRemaining = remainingSeconds,
            })
        end,
        onTimeout = function()
            ns.QueryStateMachine:Transition(QueryState.TIMED_OUT, {
                innData = innData,
                players = {},
                fromCache = false,
                isCapped = false,
                cooldownRemaining = 0,
            })
        end,
    })
end

function DiscoveryManager:OnInitialize()
    self:RegisterProvider(ns.WhoProvider, true)
end
