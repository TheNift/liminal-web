local _, ns = ...

local DiscoveryManager = ns:RegisterModule("DiscoveryManager")

DiscoveryManager.providers = {}
DiscoveryManager.primaryProvider = nil
DiscoveryManager.refreshTimer = nil
DiscoveryManager.activeInnData = nil
DiscoveryManager.activeOptions = nil
DiscoveryManager.activeBasePlayers = nil

local function CancelPendingRefreshTimer()
    if DiscoveryManager.refreshTimer then
        DiscoveryManager.refreshTimer:Cancel()
        DiscoveryManager.refreshTimer = nil
    end
end

local function IsRecordValidForEntry(record, entry)
    if not record then
        return false
    end
    if record.source == "WHISPER" or record.source == "SELF" then
        return true
    end
    local recordZone = record.zone or ""
    local entryArea = entry.area or ""
    if recordZone == "" or entryArea == "" then
        return true
    end
    return recordZone:lower() == entryArea:lower()
end

local function SortMergedPlayers(left, right)
    local leftResting = left.isResting == true
    local rightResting = right.isResting == true
    if leftResting ~= rightResting then
        return leftResting
    end
    local leftShared = left.isSharedNetworkHost == true
    local rightShared = right.isSharedNetworkHost == true
    if leftShared ~= rightShared then
        return leftShared
    end
    local leftMatchedInn = left.matchesSelectedInn == true
    local rightMatchedInn = right.matchesSelectedInn == true
    if leftMatchedInn ~= rightMatchedInn then
        return leftMatchedInn
    end
    if left.level ~= right.level then
        return (left.level or 0) > (right.level or 0)
    end
    return (left.name or "") < (right.name or "")
end

local function BuildMergedPlayers(basePlayers, innData, options)
    local merged = {}
    local byNormalized = {}

    for _, entry in ipairs(basePlayers or {}) do
        local record = ns.RestingBeacon and ns.RestingBeacon:GetPeerStatus(entry.name) or nil
        local isValid = IsRecordValidForEntry(record, entry)
        local nextIsResting = isValid and record.isResting == true or false
        local nextSubzone = isValid and (record.subzone or "") or ""
        local nextHasBeacon = isValid

        local mergedEntry = {
            name = entry.name,
            displayName = entry.displayName,
            level = entry.level,
            className = entry.className,
            classFilename = entry.classFilename,
            guild = entry.guild,
            area = entry.area,
            guid = entry.guid,
            source = entry.source,
            isResting = nextIsResting,
            restingSubzone = nextSubzone,
            hasAddonBeacon = nextHasBeacon,
            isSharedNetworkHost = false,
            sharedHostName = nil,
            matchesSelectedInn = false,
        }

        local normalized = ns:NormalizePlayerName(entry.name)
        if normalized ~= "" then
            byNormalized[normalized] = mergedEntry
        end
        table.insert(merged, mergedEntry)
    end

    if ns.SharedScrollsProvider and innData then
        local sharedHosts = ns.SharedScrollsProvider:GetHostsForInn(innData, options)
        for _, host in ipairs(sharedHosts) do
            local normalized = ns:NormalizePlayerName(host.name)
            local existing = normalized ~= "" and byNormalized[normalized] or nil
            if existing then
                existing.isResting = true
                existing.isSharedNetworkHost = true
                existing.sharedHostName = host.sharedHostName or host.name
                existing.hasAddonBeacon = true
                existing.matchesSelectedInn = host.matchesSelectedInn == true
                if host.restingSubzone and host.restingSubzone ~= "" then
                    existing.restingSubzone = host.restingSubzone
                end
                if (not existing.area or existing.area == "") and host.area and host.area ~= "" then
                    existing.area = host.area
                end
                if (not existing.level or existing.level == 0) and host.level and host.level > 0 then
                    existing.level = host.level
                end
                if not existing.guid and host.guid then
                    existing.guid = host.guid
                end
            else
                if normalized ~= "" then
                    byNormalized[normalized] = host
                end
                table.insert(merged, host)
            end
        end
    end

    table.sort(merged, SortMergedPlayers)
    return merged
end

local function HavePlayerListsChanged(previousList, nextList)
    local prevCount = previousList and #previousList or 0
    local nextCount = nextList and #nextList or 0
    if prevCount ~= nextCount then
        return true
    end
    for index = 1, nextCount do
        local prevEntry = previousList[index]
        local nextEntry = nextList[index]
        if prevEntry.name ~= nextEntry.name
            or prevEntry.isResting ~= nextEntry.isResting
            or prevEntry.isSharedNetworkHost ~= nextEntry.isSharedNetworkHost
            or prevEntry.restingSubzone ~= nextEntry.restingSubzone
            or prevEntry.matchesSelectedInn ~= nextEntry.matchesSelectedInn
            or prevEntry.hasAddonBeacon ~= nextEntry.hasAddonBeacon
        then
            return true
        end
    end
    return false
end

local function HasPlayerInCurrentList(normalizedName)
    local players = ns.QueryStateMachine.players
    if not players or #players == 0 then
        return false
    end
    for _, entry in ipairs(players) do
        if ns:NormalizePlayerName(entry.name) == normalizedName then
            return true
        end
    end
    return false
end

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
    CancelPendingRefreshTimer()
    self.activeInnData = nil
    self.activeOptions = nil
    self.activeBasePlayers = nil
    if ns.RestingBeacon then
        ns.RestingBeacon:CancelProbes()
    end
    if self.primaryProvider and self.primaryProvider.CancelActiveQuery then
        self.primaryProvider:CancelActiveQuery()
    end
    ns.QueryStateMachine:Reset()
end

function DiscoveryManager:ScheduleRestingListRefresh()
    if self.refreshTimer then
        return
    end
    self.refreshTimer = C_Timer.NewTimer(ns.constants.RESTING_UI_REFRESH_DEBOUNCE_SECONDS, function()
        DiscoveryManager.refreshTimer = nil
        local state = ns.QueryStateMachine.state
        local QueryState = ns.QueryStateMachine.QueryState
        if state ~= QueryState.READY and state ~= QueryState.THROTTLED then
            return
        end
        if not DiscoveryManager.activeInnData then
            return
        end
        local updatedPlayers = BuildMergedPlayers(
            DiscoveryManager.activeBasePlayers,
            DiscoveryManager.activeInnData,
            DiscoveryManager.activeOptions
        )
        if HavePlayerListsChanged(ns.QueryStateMachine.players, updatedPlayers) then
            ns.QueryStateMachine:UpdatePlayers(updatedPlayers)
        end
    end)
end

function DiscoveryManager:QueryInn(innData, forceRefresh)
    if not innData or not self.primaryProvider then
        return
    end

    CancelPendingRefreshTimer()
    if ns.RestingBeacon then
        ns.RestingBeacon:CancelProbes()
    end

    local options = self:GetCurrentOptions(forceRefresh)
    local QueryState = ns.QueryStateMachine.QueryState

    self.activeInnData = innData
    self.activeOptions = options
    self.activeBasePlayers = {}

    ns.QueryStateMachine:Transition(QueryState.QUERYING, {
        innData = innData,
        players = {},
        fromCache = false,
        isCapped = false,
        cooldownRemaining = 0,
    })

    self.primaryProvider:Query(innData, options, {
        onSuccess = function(players, fromCache, isCapped)
            if DiscoveryManager.activeInnData ~= innData then
                return
            end
            DiscoveryManager.activeBasePlayers = players or {}
            local mergedPlayers = BuildMergedPlayers(DiscoveryManager.activeBasePlayers, innData, options)
            ns.QueryStateMachine:Transition(QueryState.READY, {
                innData = innData,
                players = mergedPlayers,
                fromCache = fromCache,
                isCapped = isCapped == true,
                cooldownRemaining = 0,
            })
            if ns.RestingBeacon and #mergedPlayers > 0 then
                ns.RestingBeacon:ProbePlayers(mergedPlayers, options.forceRefresh)
            end
        end,
        onThrottled = function(remainingSeconds, fallbackPlayers, isCapped)
            if DiscoveryManager.activeInnData ~= innData then
                return
            end
            DiscoveryManager.activeBasePlayers = fallbackPlayers or {}
            local mergedPlayers = BuildMergedPlayers(DiscoveryManager.activeBasePlayers, innData, options)
            local hasWhoCache = fallbackPlayers ~= nil and #fallbackPlayers > 0
            ns.QueryStateMachine:Transition(QueryState.THROTTLED, {
                innData = innData,
                players = mergedPlayers,
                fromCache = hasWhoCache,
                isCapped = isCapped == true,
                cooldownRemaining = remainingSeconds,
            })
            if ns.RestingBeacon and #mergedPlayers > 0 then
                ns.RestingBeacon:ProbePlayers(mergedPlayers, false)
            end
        end,
        onTimeout = function()
            if DiscoveryManager.activeInnData ~= innData then
                return
            end
            DiscoveryManager.activeBasePlayers = {}
            local mergedPlayers = BuildMergedPlayers(DiscoveryManager.activeBasePlayers, innData, options)
            ns.QueryStateMachine:Transition(QueryState.TIMED_OUT, {
                innData = innData,
                players = mergedPlayers,
                fromCache = false,
                isCapped = false,
                cooldownRemaining = 0,
            })
        end,
    })
end

function DiscoveryManager:OnInitialize()
    self:RegisterProvider(ns.WhoProvider, true)
    if ns.RestingBeacon then
        ns.RestingBeacon:Subscribe(function(normalizedName)
            local state = ns.QueryStateMachine.state
            local QueryState = ns.QueryStateMachine.QueryState
            if state ~= QueryState.READY and state ~= QueryState.THROTTLED then
                return
            end
            if HasPlayerInCurrentList(normalizedName) then
                DiscoveryManager:ScheduleRestingListRefresh()
            end
        end)
    end
    if ns.SharedScrollsProvider then
        ns.SharedScrollsProvider:SubscribeHostsChanged(function()
            local state = ns.QueryStateMachine.state
            local QueryState = ns.QueryStateMachine.QueryState
            if (state == QueryState.READY or state == QueryState.THROTTLED) and DiscoveryManager.activeInnData then
                DiscoveryManager:ScheduleRestingListRefresh()
            end
        end)
    end
end
