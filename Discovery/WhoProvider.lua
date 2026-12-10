local _, ns = ...

local WhoProvider = ns:RegisterModule("WhoProvider")

WhoProvider.id = "who"
WhoProvider.lastWhoTimestamp = 0
WhoProvider.activeQuery = nil
WhoProvider.timeoutTimer = nil
WhoProvider.suppressedFrames = {}
WhoProvider.hookedRestoreFrames = {}
WhoProvider.cache = {}

local function GetCacheKey(zoneName, options)
    local classTag = options.magesOnly and "MAGE" or "ALL"
    local selfTag = options.excludeSelf and "NOSELF" or "WITHSELF"
    return (zoneName or "") .. "::" .. classTag .. "::" .. selfTag
end

local function RestoreBlizzardWhoFrames()
    for targetFrame in pairs(WhoProvider.suppressedFrames) do
        targetFrame:RegisterEvent("WHO_LIST_UPDATE")
        WhoProvider.suppressedFrames[targetFrame] = nil
    end
end

local function EnsureRestoreHook(targetFrame)
    if not targetFrame or WhoProvider.hookedRestoreFrames[targetFrame] then
        return
    end
    WhoProvider.hookedRestoreFrames[targetFrame] = true
    targetFrame:HookScript("OnShow", function()
        RestoreBlizzardWhoFrames()
    end)
end

local function SuppressWhoFrameIfHidden(eventFrame, visibilityFrame)
    if not eventFrame then
        return
    end
    EnsureRestoreHook(eventFrame)
    if visibilityFrame and visibilityFrame ~= eventFrame then
        EnsureRestoreHook(visibilityFrame)
    end
    local hostFrame = visibilityFrame or eventFrame
    if hostFrame:IsShown() then
        return
    end
    if eventFrame:IsEventRegistered("WHO_LIST_UPDATE") then
        eventFrame:UnregisterEvent("WHO_LIST_UPDATE")
        WhoProvider.suppressedFrames[eventFrame] = true
    end
end

local function SuppressBlizzardWhoFrames()
    SuppressWhoFrameIfHidden(_G.FriendsFrame, _G.FriendsFrame)
    SuppressWhoFrameIfHidden(_G.WhoFrame, _G.FriendsFrame)
    SuppressWhoFrameIfHidden(_G.LFGWhoListFrame, _G.LFGParentFrame or _G.LFGWhoListFrame)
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

function WhoProvider:GetCachedEntry(innData, options)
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
    return entry
end

function WhoProvider:CancelActiveQuery()
    CancelTimeoutTimer()
    self.activeQuery = nil
end

function WhoProvider:ParseWhoResults(options)
    local results = {}
    local numReturned, totalCount = C_FriendList.GetNumWhoResults()
    numReturned = numReturned or 0
    totalCount = totalCount or numReturned
    local isCapped = numReturned >= ns.constants.MAX_WHO_RESULTS or totalCount > ns.constants.MAX_WHO_RESULTS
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
    return results, isCapped
end

function WhoProvider:Query(innData, options, callbacks)
    if not innData or not innData.zoneName then
        return false
    end

    local cachedEntry = (not options.forceRefresh) and self:GetCachedEntry(innData, options) or nil
    if cachedEntry then
        callbacks.onSuccess(cachedEntry.players, true, cachedEntry.isCapped)
        return true
    end

    local remaining = self:GetCooldownRemaining()
    if remaining > 0 then
        local staleEntry = self:GetCachedEntry(innData, options)
        callbacks.onThrottled(remaining, staleEntry and staleEntry.players or {}, staleEntry and staleEntry.isCapped or false)
        return false
    end

    self:CancelActiveQuery()
    self.activeQuery = {
        innData = innData,
        options = options,
        callbacks = callbacks,
    }

    SuppressBlizzardWhoFrames()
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

    local players, isCapped = WhoProvider:ParseWhoResults(completedQuery.options)
    local cacheKey = GetCacheKey(completedQuery.innData.zoneName, completedQuery.options)
    WhoProvider.cache[cacheKey] = {
        timestamp = GetTime(),
        players = players,
        isCapped = isCapped,
    }

    if completedQuery.callbacks and completedQuery.callbacks.onSuccess then
        completedQuery.callbacks.onSuccess(players, false, isCapped)
    end
end

function WhoProvider:OnInitialize()
    ns.Events:RegisterEvent("WHO_LIST_UPDATE", WhoProvider.HandleWhoListUpdate)

    EnsureRestoreHook(_G.FriendsFrame)
    EnsureRestoreHook(_G.WhoFrame)
    EnsureRestoreHook(_G.LFGParentFrame)
    EnsureRestoreHook(_G.LFGWhoListFrame)

    if C_FriendList and C_FriendList.SendWho then
        hooksecurefunc(C_FriendList, "SendWho", function(_, origin)
            WhoProvider.lastWhoTimestamp = GetTime()
            if origin ~= nil then
                RestoreBlizzardWhoFrames()
            end
        end)
    end
end
