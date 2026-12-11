local _, ns = ...

local RestingBeacon = ns:RegisterModule("RestingBeacon")

local ProbeState = {
    IDLE = "IDLE",
    PROBING = "PROBING",
}

local SendOutcome = {
    SENT = "SENT",
    THROTTLED = "THROTTLED",
    LOCKDOWN = "LOCKDOWN",
}

local MAX_FIELD_LENGTH = 64
local PROBE_TICK_SECONDS = 0.25
local GUILD_BROADCAST_DEBOUNCE_SECONDS = 1.5
local LOGIN_GUILD_SYNC_DELAY_SECONDS = 2.5

local CAPITAL_CITY_MAP_IDS = {
    [1453] = true,
    [1454] = true,
    [1455] = true,
    [1456] = true,
    [1457] = true,
    [1458] = true,
}

local SLEEPING_BAG_AURA_IDS = {
    [1331671] = true,
    [429960] = true,
}

RestingBeacon.ProbeState = ProbeState
RestingBeacon.probeState = ProbeState.IDLE
RestingBeacon.enabled = false
RestingBeacon.peerRecords = {}
RestingBeacon.lastProbedAt = {}
RestingBeacon.recentlyWhispered = {}
RestingBeacon.lastReplyToSender = {}
RestingBeacon.probeQueue = {}
RestingBeacon.queuedLookup = {}
RestingBeacon.allowance = ns.constants.RESTING_WHISPER_BURST
RestingBeacon.lastRefillTime = 0
RestingBeacon.probeTicker = nil
RestingBeacon.guildBroadcastTimer = nil
RestingBeacon.guildReplyTimer = nil
RestingBeacon.lastGuildSignature = nil

local subscribers = {}

local function BuildGlobalStringPattern(globalString)
    if type(globalString) ~= "string" or globalString == "" then
        return nil
    end
    local escaped = globalString:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    return "^" .. escaped:gsub("%%%%s", "(.+)") .. "$"
end

local PLAYER_NOT_FOUND_PATTERN = BuildGlobalStringPattern(ERR_CHAT_PLAYER_NOT_FOUND_S)

local function GetAddMessageEventFilterFunc()
    if ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter then
        return ChatFrameUtil.AddMessageEventFilter
    end
    return _G.ChatFrame_AddMessageEventFilter
end

local function SanitizeField(rawText)
    local safeText = ns.SecretGuards:SafeString(rawText)
    if not safeText or safeText == "" then
        return ""
    end
    local cleaned = safeText:gsub("[|\r\n]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    if #cleaned > MAX_FIELD_LENGTH then
        cleaned = cleaned:sub(1, MAX_FIELD_LENGTH)
    end
    return cleaned
end

local function GetSelfNormalizedName()
    local playerName = ns.SecretGuards:SafeString(UnitName("player"))
    if not playerName then
        return ""
    end
    return ns:NormalizePlayerName(playerName)
end

local function HasSleepingBagAura()
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        for spellID in pairs(SLEEPING_BAG_AURA_IDS) do
            if C_UnitAuras.GetPlayerAuraBySpellID(spellID) then
                return true
            end
        end
        return false
    end
    if UnitBuff then
        for index = 1, 40 do
            local name, _, _, _, _, _, _, _, _, spellID = UnitBuff("player", index)
            if not name then
                break
            end
            if spellID and SLEEPING_BAG_AURA_IDS[spellID] then
                return true
            end
        end
    end
    return false
end

local function IsValidInnOrCityResting()
    if not IsResting or not IsResting() then
        return false
    end
    local currentMapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if currentMapID and CAPITAL_CITY_MAP_IDS[currentMapID] then
        return true
    end
    if HasSleepingBagAura() then
        return false
    end
    return true
end

local function IsMessagingLockedDown()
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        return true
    end
    return false
end

local function SendAddonRaw(payload, distribution, target)
    if IsMessagingLockedDown() then
        return SendOutcome.LOCKDOWN
    end
    local sendFunc = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or rawget(_G, "SendAddonMessage")
    if not sendFunc then
        return SendOutcome.SENT
    end
    local safeTarget = nil
    if distribution == "WHISPER" then
        safeTarget = ns.SecretGuards:SafeString(target)
        if not safeTarget or safeTarget == "" then
            return SendOutcome.SENT
        end
    end

    local ok, result = pcall(sendFunc, ns.constants.ADDON_COMM_PREFIX, payload, distribution, safeTarget)
    if not ok or type(result) ~= "number" then
        return SendOutcome.SENT
    end

    local resultCodes = rawget(_G, "Enum") and Enum.SendAddonMessageResult or {}
    if resultCodes.AddOnMessageLockdown ~= nil and result == resultCodes.AddOnMessageLockdown then
        return SendOutcome.LOCKDOWN
    end
    if result == (resultCodes.AddonMessageThrottle or 3) or result == (resultCodes.ChannelThrottle or 8) then
        return SendOutcome.THROTTLED
    end
    return SendOutcome.SENT
end

local function RefillAllowance()
    local now = GetTime()
    if RestingBeacon.lastRefillTime <= 0 then
        RestingBeacon.lastRefillTime = now
        return
    end
    local elapsed = now - RestingBeacon.lastRefillTime
    if elapsed > 0 then
        local burst = ns.constants.RESTING_WHISPER_BURST
        local rate = ns.constants.RESTING_WHISPER_RATE_PER_SECOND
        RestingBeacon.allowance = math.min(burst, RestingBeacon.allowance + elapsed * rate)
        RestingBeacon.lastRefillTime = now
    end
end

local function ConsumeToken()
    RefillAllowance()
    if RestingBeacon.allowance < 1 then
        return false
    end
    RestingBeacon.allowance = RestingBeacon.allowance - 1
    return true
end

local function BuildQueryPayload()
    return "Q|" .. ns.constants.ADDON_COMM_VERSION
end

local function BuildStatusPayload()
    local isResting = IsValidInnOrCityResting()
    local zoneName = SanitizeField(GetRealZoneText and GetRealZoneText() or "")
    local subzoneName = SanitizeField(GetSubZoneText and GetSubZoneText() or "")
    local taxiScore = ns.Database and ns.Database:GetTaxiScore() or 0
    return string.format(
        "S|%s|%s|%s|%s|%d",
        ns.constants.ADDON_COMM_VERSION,
        isResting and "1" or "0",
        zoneName,
        subzoneName,
        taxiScore
    )
end

local function ParseAddonPayload(rawPayload)
    local kind, version, remainder = rawPayload:match("^([^|]+)|([^|]+)|?(.*)$")
    if not kind or not version then
        return nil
    end
    if kind == "Q" then
        return { kind = "Q", version = version }
    end
    if kind == "S" then
        local restingFlag, zoneName, tail = remainder:match("^([01])|([^|]*)|?(.*)$")
        if not restingFlag then
            return nil
        end
        local subzoneName, scoreToken = (tail or ""):match("^([^|]*)|?(.*)$")
        local parsedScore = tonumber(scoreToken)
        if parsedScore and parsedScore >= 0 then
            parsedScore = math.floor(parsedScore)
        else
            parsedScore = nil
        end
        return {
            kind = "S",
            version = version,
            isResting = restingFlag == "1",
            zone = zoneName or "",
            subzone = subzoneName or "",
            taxiScore = parsedScore,
        }
    end
    return nil
end

local function PruneRecentlyWhispered(now)
    local ttl = ns.constants.RESTING_NOT_FOUND_SUPPRESS_SECONDS * 2
    for normalizedName, sentAt in pairs(RestingBeacon.recentlyWhispered) do
        if (now - sentAt) > ttl then
            RestingBeacon.recentlyWhispered[normalizedName] = nil
        end
    end
end

function RestingBeacon:IsLocalPlayerResting()
    return IsValidInnOrCityResting()
end

function RestingBeacon:Subscribe(callback)
    subscribers[callback] = true
end

function RestingBeacon:Unsubscribe(callback)
    subscribers[callback] = nil
end

function RestingBeacon:NotifyPeerUpdated(normalizedName, record)
    for callback in pairs(subscribers) do
        callback(normalizedName, record)
    end
end

function RestingBeacon:GetLocalStatus()
    return {
        isResting = IsValidInnOrCityResting(),
        zone = SanitizeField(GetRealZoneText and GetRealZoneText() or ""),
        subzone = SanitizeField(GetSubZoneText and GetSubZoneText() or ""),
        taxiScore = ns.Database and ns.Database:GetTaxiScore() or 0,
        updatedAt = GetTime(),
        source = "SELF",
    }
end

function RestingBeacon:GetPeerStatus(playerName)
    local normalized = ns:NormalizePlayerName(playerName)
    if normalized == "" then
        return nil
    end
    if normalized == GetSelfNormalizedName() then
        return self:GetLocalStatus()
    end

    local record = self.peerRecords[normalized]
    if not record then
        return nil
    end

    local ttl = record.source == "GUILD"
        and ns.constants.GUILD_RESTING_TTL_SECONDS
        or ns.constants.RESTING_STATUS_TTL_SECONDS
    if (GetTime() - record.updatedAt) > ttl then
        self.peerRecords[normalized] = nil
        return nil
    end
    return record
end

function RestingBeacon:StopProbeTicker()
    if self.probeTicker then
        self.probeTicker:Cancel()
        self.probeTicker = nil
    end
end

function RestingBeacon:CancelProbes()
    self:StopProbeTicker()
    self.probeQueue = {}
    self.queuedLookup = {}
    self.probeState = ProbeState.IDLE
end

function RestingBeacon:PumpProbeQueue()
    if self.probeState ~= ProbeState.PROBING then
        return
    end

    RefillAllowance()
    local payload = BuildQueryPayload()
    local now = GetTime()

    while self.probeQueue[1] and self.allowance >= 1 do
        local item = self.probeQueue[1]
        local outcome = SendAddonRaw(payload, "WHISPER", item.name)
        if outcome == SendOutcome.THROTTLED then
            self.allowance = 0
            break
        end
        if outcome == SendOutcome.LOCKDOWN then
            self:CancelProbes()
            return
        end

        table.remove(self.probeQueue, 1)
        self.queuedLookup[item.normalized] = nil
        self.allowance = self.allowance - 1
        self.lastProbedAt[item.normalized] = now
        self.recentlyWhispered[item.normalized] = now
    end

    PruneRecentlyWhispered(now)

    if not self.probeQueue[1] then
        self:StopProbeTicker()
        self.probeState = ProbeState.IDLE
    end
end

function RestingBeacon:ProbePlayers(players, forceRefresh)
    self:CancelProbes()
    if not players or #players == 0 or IsMessagingLockedDown() then
        return
    end

    local now = GetTime()
    local selfNormalized = GetSelfNormalizedName()
    local probeCooldown = ns.constants.RESTING_PROBE_COOLDOWN_SECONDS

    for _, entry in ipairs(players) do
        local fullName = entry and entry.name
        local normalized = ns:NormalizePlayerName(fullName)
        if normalized ~= "" and normalized ~= selfNormalized and not self.queuedLookup[normalized] then
            local lastProbe = self.lastProbedAt[normalized] or 0
            local record = self:GetPeerStatus(fullName)
            local hasFreshWhisperRecord = record ~= nil and record.source == "WHISPER" and (now - record.updatedAt) < probeCooldown
            local hasFreshGuildRecord = record ~= nil and record.source == "GUILD" and (now - record.updatedAt) < probeCooldown
            local probedRecently = (now - lastProbe) < probeCooldown

            local shouldProbe = forceRefresh or (not probedRecently and not hasFreshWhisperRecord and not hasFreshGuildRecord)
            if shouldProbe then
                self.queuedLookup[normalized] = true
                table.insert(self.probeQueue, {
                    name = fullName,
                    normalized = normalized,
                })
            end
        end
    end

    if not self.probeQueue[1] then
        return
    end

    self.probeState = ProbeState.PROBING
    self:PumpProbeQueue()

    if self.probeState == ProbeState.PROBING and not self.probeTicker then
        self.probeTicker = C_Timer.NewTicker(PROBE_TICK_SECONDS, function()
            RestingBeacon:PumpProbeQueue()
        end)
    end
end

function RestingBeacon:BroadcastGuildStatus(forceSend)
    if not self.enabled or not IsInGuild or not IsInGuild() then
        return
    end
    local payload = BuildStatusPayload()
    if not forceSend and payload == self.lastGuildSignature then
        return
    end
    if not ConsumeToken() then
        return
    end
    local outcome = SendAddonRaw(payload, "GUILD")
    if outcome == SendOutcome.SENT then
        self.lastGuildSignature = payload
    elseif outcome == SendOutcome.THROTTLED then
        self.allowance = 0
    end
end

function RestingBeacon:ScheduleGuildBroadcast(forceSend)
    if not self.enabled or not IsInGuild or not IsInGuild() then
        return
    end
    if self.guildBroadcastTimer then
        self.guildBroadcastTimer:Cancel()
        self.guildBroadcastTimer = nil
    end
    self.guildBroadcastTimer = C_Timer.NewTimer(GUILD_BROADCAST_DEBOUNCE_SECONDS, function()
        RestingBeacon.guildBroadcastTimer = nil
        RestingBeacon:BroadcastGuildStatus(forceSend)
    end)
end

function RestingBeacon:RequestGuildRestingSync()
    if not self.enabled or not IsInGuild or not IsInGuild() then
        return
    end
    self:BroadcastGuildStatus(true)
    if ConsumeToken() then
        local outcome = SendAddonRaw(BuildQueryPayload(), "GUILD")
        if outcome == SendOutcome.THROTTLED then
            self.allowance = 0
        end
    end
end

function RestingBeacon:HandleIncomingQuery(distribution, sender, normalizedSender)
    local now = GetTime()
    if distribution == "WHISPER" then
        local lastReply = self.lastReplyToSender[normalizedSender] or 0
        if (now - lastReply) < ns.constants.RESTING_REPLY_COOLDOWN_SECONDS then
            return
        end
        if not ConsumeToken() then
            return
        end
        local outcome = SendAddonRaw(BuildStatusPayload(), "WHISPER", sender)
        if outcome == SendOutcome.SENT then
            self.lastReplyToSender[normalizedSender] = now
        elseif outcome == SendOutcome.THROTTLED then
            self.allowance = 0
        end
    elseif distribution == "GUILD" then
        if not IsValidInnOrCityResting() then
            return
        end
        if self.guildReplyTimer then
            self.guildReplyTimer:Cancel()
            self.guildReplyTimer = nil
        end
        local jitterDelay = 0.3 + math.random() * 1.5
        self.guildReplyTimer = C_Timer.NewTimer(jitterDelay, function()
            RestingBeacon.guildReplyTimer = nil
            if IsValidInnOrCityResting() then
                RestingBeacon:BroadcastGuildStatus(true)
            end
        end)
    end
end

function RestingBeacon.HandleAddonMessage(_, prefix, rawPayload, distribution, sender)
    local safePrefix = ns.SecretGuards:SafeString(prefix)
    if safePrefix ~= ns.constants.ADDON_COMM_PREFIX then
        return
    end
    local safePayload = ns.SecretGuards:SafeString(rawPayload)
    local safeDistribution = ns.SecretGuards:SafeString(distribution)
    local safeSender = ns.SecretGuards:SafeString(sender)
    if not safePayload or not safeDistribution or not safeSender then
        return
    end
    if safeDistribution ~= "WHISPER" and safeDistribution ~= "GUILD" then
        return
    end

    local normalizedSender = ns:NormalizePlayerName(safeSender)
    if normalizedSender == "" or normalizedSender == GetSelfNormalizedName() then
        return
    end

    local message = ParseAddonPayload(safePayload)
    if not message then
        return
    end

    if message.kind == "Q" then
        RestingBeacon:HandleIncomingQuery(safeDistribution, safeSender, normalizedSender)
    elseif message.kind == "S" then
        local record = {
            isResting = message.isResting,
            zone = message.zone,
            subzone = message.subzone,
            taxiScore = message.taxiScore,
            updatedAt = GetTime(),
            source = safeDistribution,
        }
        RestingBeacon.peerRecords[normalizedSender] = record
        RestingBeacon:NotifyPeerUpdated(normalizedSender, record)
    end
end

function RestingBeacon.HandleLocalStateChanged()
    RestingBeacon:ScheduleGuildBroadcast(false)
    local selfNormalized = GetSelfNormalizedName()
    if selfNormalized ~= "" then
        RestingBeacon:NotifyPeerUpdated(selfNormalized, RestingBeacon:GetLocalStatus())
    end
end

function RestingBeacon.HandleSystemMessageFilter(_, _, rawMessage)
    if not PLAYER_NOT_FOUND_PATTERN or not next(RestingBeacon.recentlyWhispered) then
        return false
    end
    local safeMessage = ns.SecretGuards:SafeString(rawMessage)
    if not safeMessage then
        return false
    end
    local matchedName = safeMessage:match(PLAYER_NOT_FOUND_PATTERN)
    if not matchedName then
        return false
    end
    local normalized = ns:NormalizePlayerName(matchedName)
    local sentAt = RestingBeacon.recentlyWhispered[normalized]
    if sentAt and (GetTime() - sentAt) <= ns.constants.RESTING_NOT_FOUND_SUPPRESS_SECONDS then
        RestingBeacon.recentlyWhispered[normalized] = nil
        return true
    end
    return false
end

function RestingBeacon:OnInitialize()
    local registerFunc = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or rawget(_G, "RegisterAddonMessagePrefix")
    if registerFunc then
        pcall(registerFunc, ns.constants.ADDON_COMM_PREFIX)
    end

    ns.Events:RegisterEvent("CHAT_MSG_ADDON", RestingBeacon.HandleAddonMessage)
    ns.Events:RegisterEvent("PLAYER_UPDATE_RESTING", RestingBeacon.HandleLocalStateChanged)
    ns.Events:RegisterEvent("ZONE_CHANGED_NEW_AREA", RestingBeacon.HandleLocalStateChanged)
    ns.Events:RegisterEvent("ZONE_CHANGED", RestingBeacon.HandleLocalStateChanged)
    ns.Events:RegisterEvent("ZONE_CHANGED_INDOORS", RestingBeacon.HandleLocalStateChanged)

    local addFilter = GetAddMessageEventFilterFunc()
    if addFilter then
        addFilter("CHAT_MSG_SYSTEM", RestingBeacon.HandleSystemMessageFilter)
    end
end

function RestingBeacon:OnEnable()
    self.enabled = true
    self.lastRefillTime = GetTime()
    C_Timer.After(LOGIN_GUILD_SYNC_DELAY_SECONDS, function()
        RestingBeacon:RequestGuildRestingSync()
    end)
end
