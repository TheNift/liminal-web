local _, ns = ...

local GroupActions = ns:RegisterModule("GroupActions")

local InviteState = {
    IDLE = "IDLE",
    INVITE_PENDING = "INVITE_PENDING",
    REQUEST_SENT = "REQUEST_SENT",
}

GroupActions.InviteState = InviteState
GroupActions.state = InviteState.IDLE
GroupActions.pendingTarget = nil
GroupActions.pendingNormalized = nil
GroupActions.pendingTimer = nil

local function BuildGlobalStringPattern(globalString)
    if type(globalString) ~= "string" or globalString == "" then
        return nil
    end
    local escaped = globalString:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    return "^" .. escaped:gsub("%%%%s", "(.+)") .. "$"
end

local ALREADY_IN_GROUP_PATTERN = BuildGlobalStringPattern(ERR_ALREADY_IN_GROUP_S)

local function GetAddMessageEventFilterFunc()
    if ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter then
        return ChatFrameUtil.AddMessageEventFilter
    end
    return _G.ChatFrame_AddMessageEventFilter
end

local function CancelPendingTimer()
    if GroupActions.pendingTimer then
        GroupActions.pendingTimer:Cancel()
        GroupActions.pendingTimer = nil
    end
end

function GroupActions:ResetState()
    CancelPendingTimer()
    self.state = InviteState.IDLE
    self.pendingTarget = nil
    self.pendingNormalized = nil
end

function GroupActions:ResolveSocialGUID(playerName, knownGuid)
    if knownGuid and ns.SecretGuards:CanRead(knownGuid) then
        return knownGuid
    end
    local normalizedTarget = ns:NormalizePlayerName(playerName)
    if normalizedTarget == "" then
        return nil
    end

    if C_FriendList and C_FriendList.GetNumFriends then
        local friendCount = C_FriendList.GetNumFriends() or 0
        for index = 1, friendCount do
            local info = C_FriendList.GetFriendInfoByIndex(index)
            if info and info.connected and info.name and info.guid then
                if ns:NormalizePlayerName(info.name) == normalizedTarget then
                    return info.guid
                end
            end
        end
    end

    if IsInGuild and IsInGuild() and GetNumGuildMembers then
        local totalMembers = GetNumGuildMembers() or 0
        for index = 1, totalMembers do
            local fullName, _, _, _, _, _, _, _, isOnline, _, _, _, _, _, _, _, guid = GetGuildRosterInfo(index)
            if isOnline and fullName and guid then
                if ns:NormalizePlayerName(fullName) == normalizedTarget then
                    return guid
                end
            end
        end
    end

    return nil
end

function GroupActions:DetectKnownPartyMembership(playerName, knownGuid)
    local normalizedTarget = ns:NormalizePlayerName(playerName)
    local visibleUnits = { "target", "mouseover", "focus" }
    for _, unitToken in ipairs(visibleUnits) do
        if UnitExists(unitToken) and UnitIsPlayer(unitToken) then
            local unitName = ns.SecretGuards:SafeString(UnitName(unitToken))
            if unitName and ns:NormalizePlayerName(unitName) == normalizedTarget then
                if UnitInParty(unitToken) or UnitInRaid(unitToken) then
                    return "SAME_GROUP"
                end
                if UnitInAnyGroup and UnitInAnyGroup(unitToken, LE_PARTY_CATEGORY_HOME) then
                    return "OTHER_GROUP"
                end
                return "SOLO"
            end
        end
    end

    if C_SocialQueue and C_SocialQueue.GetGroupForPlayer then
        local socialGuid = self:ResolveSocialGUID(playerName, knownGuid)
        if socialGuid then
            local groupGuid, isSoloQueueParty = C_SocialQueue.GetGroupForPlayer(socialGuid)
            if groupGuid and not isSoloQueueParty then
                return "OTHER_GROUP"
            end
        end
    end

    return "UNKNOWN"
end

function GroupActions:RequestJoinParty(playerName)
    if C_PartyInfo and C_PartyInfo.RequestInviteFromUnit then
        C_PartyInfo.RequestInviteFromUnit(playerName)
    end
end

function GroupActions:InviteOrRequest(playerEntry, innData)
    local playerName = type(playerEntry) == "table" and playerEntry.name or playerEntry
    local knownGuid = type(playerEntry) == "table" and playerEntry.guid or nil
    if type(playerName) ~= "string" or playerName == "" then
        return
    end

    if ns.TravelTracker then
        ns.TravelTracker:RecordArrangedContact(playerName, innData, "INVITE")
    end

    local status = self:DetectKnownPartyMembership(playerName, knownGuid)
    if status == "SAME_GROUP" then
        return
    end

    if status == "OTHER_GROUP" then
        self:ResetState()
        self.state = InviteState.REQUEST_SENT
        self:RequestJoinParty(playerName)
        self.pendingTimer = C_Timer.NewTimer(ns.constants.INVITE_FALLBACK_TIMEOUT_SECONDS, function()
            self:ResetState()
        end)
        return
    end

    self:ResetState()
    self.state = InviteState.INVITE_PENDING
    self.pendingTarget = playerName
    self.pendingNormalized = ns:NormalizePlayerName(playerName)
    self.pendingTimer = C_Timer.NewTimer(ns.constants.INVITE_FALLBACK_TIMEOUT_SECONDS, function()
        self:ResetState()
    end)

    if C_PartyInfo and C_PartyInfo.InviteUnit then
        C_PartyInfo.InviteUnit(playerName)
    end
end

function GroupActions.HandleSystemMessageFilter(_, _, rawMessage)
    if GroupActions.state ~= InviteState.INVITE_PENDING then
        return false
    end
    if not ALREADY_IN_GROUP_PATTERN then
        return false
    end
    local safeMessage = ns.SecretGuards:SafeString(rawMessage)
    if not safeMessage then
        return false
    end
    local matchedName = safeMessage:match(ALREADY_IN_GROUP_PATTERN)
    if not matchedName then
        return false
    end
    if ns:NormalizePlayerName(matchedName) ~= GroupActions.pendingNormalized then
        return false
    end

    local targetName = GroupActions.pendingTarget
    CancelPendingTimer()
    GroupActions.state = InviteState.REQUEST_SENT
    GroupActions.pendingTarget = nil
    GroupActions.pendingNormalized = nil
    GroupActions.pendingTimer = C_Timer.NewTimer(ns.constants.INVITE_FALLBACK_TIMEOUT_SECONDS, function()
        GroupActions:ResetState()
    end)

    C_Timer.After(0, function()
        GroupActions:RequestJoinParty(targetName)
    end)

    return true
end

function GroupActions:OnInitialize()
    local addFilter = GetAddMessageEventFilterFunc()
    if addFilter then
        addFilter("CHAT_MSG_SYSTEM", GroupActions.HandleSystemMessageFilter)
    end
end
