local _, ns = ...

local DiscoveryManager = ns:RegisterModule("DiscoveryManager")

DiscoveryManager.providers = {}
DiscoveryManager.primaryProvider = nil
DiscoveryManager.refreshTimer = nil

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

local function SortEnrichedPlayers(left, right)
    local leftResting = left.isResting == true
    local rightResting = right.isResting == true
    if leftResting ~= rightResting then
        return leftResting
    end
    if left.level ~= right.level then
        return (left.level or 0) > (right.level or 0)
    end
    return (left.name or "") < (right.name or "")
end

local function EnrichAndSortPlayers(players)
    local enriched = {}
    local changed = false

    for _, entry in ipairs(players or {}) do
        local record = ns.RestingBeacon and ns.RestingBeacon:GetPeerStatus(entry.name) or nil
        local isValid = IsRecordValidForEntry(record, entry)
        local nextIsResting = isValid and record.isResting == true or false
        local nextSubzone = isValid and (record.subzone or "") or ""
        local nextHasBeacon = isValid

        if entry.isResting ~= nextIsResting or entry.restingSubzone ~= nextSubzone or entry.hasAddonBeacon ~= nextHasBeacon then
            changed = true
        end

        table.insert(enriched, {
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
        })
    end

    table.sort(enriched, SortEnrichedPlayers)
    return enriched, changed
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
        local currentPlayers = ns.QueryStateMachine.players
        if not currentPlayers or #currentPlayers == 0 then
            return
        end
        local updatedPlayers, changed = EnrichAndSortPlayers(currentPlayers)
        if changed then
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

    ns.QueryStateMachine:Transition(QueryState.QUERYING, {
        innData = innData,
        players = {},
        fromCache = false,
        isCapped = false,
        cooldownRemaining = 0,
    })

    self.primaryProvider:Query(innData, options, {
        onSuccess = function(players, fromCache, isCapped)
            local enrichedPlayers = EnrichAndSortPlayers(players)
            ns.QueryStateMachine:Transition(QueryState.READY, {
                innData = innData,
                players = enrichedPlayers,
                fromCache = fromCache,
                isCapped = isCapped == true,
                cooldownRemaining = 0,
            })
            if ns.RestingBeacon and #enrichedPlayers > 0 then
                ns.RestingBeacon:ProbePlayers(enrichedPlayers, options.forceRefresh)
            end
        end,
        onThrottled = function(remainingSeconds, fallbackPlayers, isCapped)
            local enrichedPlayers = EnrichAndSortPlayers(fallbackPlayers)
            ns.QueryStateMachine:Transition(QueryState.THROTTLED, {
                innData = innData,
                players = enrichedPlayers,
                fromCache = #enrichedPlayers > 0,
                isCapped = isCapped == true,
                cooldownRemaining = remainingSeconds,
            })
            if ns.RestingBeacon and #enrichedPlayers > 0 then
                ns.RestingBeacon:ProbePlayers(enrichedPlayers, false)
            end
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
end
