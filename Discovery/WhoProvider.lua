local _, ns = ...

local WhoProvider = ns:RegisterModule("WhoProvider")

WhoProvider.id = "who"
WhoProvider.lastWhoTimestamp = 0
WhoProvider.activeQuery = nil
WhoProvider.timeoutTimer = nil
WhoProvider.friendsFrameSuppressed = false
WhoProvider.cache = {}

local function GetCacheKey(zoneName, options)
    local classTag = options.magesOnly and "MAGE" or "ALL"
    local selfTag = options.excludeSelf and "NOSELF" or "WITHSELF"
    return (zoneName or "") .. "::" .. classTag .. "::" .. selfTag
end

local function RestoreFriendsFrameWhoEvent()
    if WhoProvider.friendsFrameSuppressed and FriendsFrame then
        FriendsFrame:RegisterEvent("WHO_LIST_UPDATE")
        WhoProvider.friendsFrameSuppressed = false
    end
end

local function SuppressFriendsFrameWhoEvent()
    if FriendsFrame and not FriendsFrame:IsShown() then
        FriendsFrame:UnregisterEvent("WHO_LIST_UPDATE")
        WhoProvider.friendsFrameSuppressed = true
    end
end

local function CancelTimeoutTimer()
    if WhoProvider.timeoutTimer then
        WhoProvider.timeoutTimer:Cancel()
        WhoProvider.timeoutTimer = nil
    end
end

local function BuildWhoQueryString(zoneName, magesOnly)
    local escapedZone = (zoneName or ""):gsub('"', "")
    if magesOnly then
        return string.format('z-"%s" c-"Mage"', escapedZone)
    end
    return string.format('z-"%s"', escapedZone)
end

local function SortPlayers(left, right)
    if left.level ~= right.level then
        return (left.level or 0) > (right.level or 0)
    end
    return (left.name or "") < (right.name or "")
end

function WhoProvider:GetCooldownRemaining()
    local elapsed = GetTime() - self.lastWhoTimestamp
    local remaining = ns.constants.WHO_THROTTLE_SECONDS - elapsed
    if remaining < 0 then
        return 0
    end
    return remaining
end

function WhoProvider:GetCachedResults(innData, options)
    if not innData or not innData.zoneName then
        return nil
    end
    local cacheKey = GetCacheKey(innData.zoneName, options)
    local entry = self.cache[cacheKey]
    if not entry then
        return nil
    end
    if (GetTime() - entry.timestamp) > ns.constants.WHO_CACHE_TTL_SECONDS then
        self.cache[cacheKey] = nil
        return nil
    end
    return entry.players
end

function WhoProvider:CancelActiveQuery()
    CancelTimeoutTimer()
    self.activeQuery = nil
end

function WhoProvider:ParseWhoResults(options)
    local results = {}
    local numReturned = C_FriendList.GetNumWhoResults() or 0
    local selfNormalized = ns:NormalizePlayerName(UnitName("player") or "")

    for index = 1, numReturned do
        local info = C_FriendList.GetWhoInfo(index)
        if info then
            local fullName = ns.SecretGuards:SafeString(info.fullName)
            local classFilename = ns.SecretGuards:SafeString(info.filename)
            local className = ns.SecretGuards:SafeString(info.classStr)
            local guildName = ns.SecretGuards:SafeString(info.fullGuildName) or ""
            local areaName = ns.SecretGuards:SafeString(info.area) or ""

            if fullName and fullName ~= "" then
                local isSelf = ns:NormalizePlayerName(fullName) == selfNormalized
                local passesSelfFilter = (not options.excludeSelf) or (not isSelf)
                local passesClassFilter = (not options.magesOnly) or (classFilename == "MAGE")

                if passesSelfFilter and passesClassFilter then
                    local shortName = fullName:match("^([^%-]+)") or fullName
                    local socialGuid = ns.GroupActions:ResolveSocialGUID(fullName)
                    table.insert(results, {
                        name = fullName,
                        displayName = shortName,
                        level = info.level or 0,
                        className = className or "",
                        classFilename = classFilename or "MAGE",
                        guild = guildName,
                        area = areaName,
                        guid = socialGuid,
                        source = self.id,
                    })
                end
            end
        end
    end

    table.sort(results, SortPlayers)
    return results
end

function WhoProvider:Query(innData, options, callbacks)
    if not innData or not innData.zoneName then
        return false
    end

    local cached = (not options.forceRefresh) and self:GetCachedResults(innData, options) or nil
    if cached then
        callbacks.onSuccess(cached, true)
        return true
    end

    local remaining = self:GetCooldownRemaining()
    if remaining > 0 then
        local staleCached = self:GetCachedResults(innData, options)
        callbacks.onThrottled(remaining, staleCached or {})
        return false
    end

    self:CancelActiveQuery()
    self.activeQuery = {
        innData = innData,
        options = options,
        callbacks = callbacks,
    }

    SuppressFriendsFrameWhoEvent()
    C_FriendList.SetWhoToUi(true)
    self.lastWhoTimestamp = GetTime()

    self.timeoutTimer = C_Timer.NewTimer(ns.constants.WHO_TIMEOUT_SECONDS, function()
        local timedOutQuery = self.activeQuery
        self.activeQuery = nil
        self.timeoutTimer = nil
        if timedOutQuery and timedOutQuery.callbacks and timedOutQuery.callbacks.onTimeout then
            timedOutQuery.callbacks.onTimeout()
        end
    end)

    local queryString = BuildWhoQueryString(innData.zoneName, options.magesOnly)
    C_FriendList.SendWho(queryString)
    return true
end

function WhoProvider:HandleWhoListUpdate()
    if not WhoProvider.activeQuery then
        return
    end

    local completedQuery = WhoProvider.activeQuery
    WhoProvider.activeQuery = nil
    CancelTimeoutTimer()

    local players = WhoProvider:ParseWhoResults(completedQuery.options)
    local cacheKey = GetCacheKey(completedQuery.innData.zoneName, completedQuery.options)
    WhoProvider.cache[cacheKey] = {
        timestamp = GetTime(),
        players = players,
    }

    if completedQuery.callbacks and completedQuery.callbacks.onSuccess then
        completedQuery.callbacks.onSuccess(players, false)
    end
end

function WhoProvider:OnInitialize()
    ns.Events:RegisterEvent("WHO_LIST_UPDATE", WhoProvider.HandleWhoListUpdate)

    if FriendsFrame then
        FriendsFrame:HookScript("OnShow", function()
            RestoreFriendsFrameWhoEvent()
        end)
    end

    if C_FriendList and C_FriendList.SendWho then
        hooksecurefunc(C_FriendList, "SendWho", function(_, origin)
            WhoProvider.lastWhoTimestamp = GetTime()
            if origin ~= nil then
                RestoreFriendsFrameWhoEvent()
            end
        end)
    end
end
