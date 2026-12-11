local _, ns = ...

local TravelTracker = ns:RegisterModule("TravelTracker")

local TeleportState = {
    IDLE = "IDLE",
    CASTING_SCROLL = "CASTING_SCROLL",
    AWAITING_ARRIVAL = "AWAITING_ARRIVAL",
}

local MAX_PARTY_SLOTS = 4
local ARRIVAL_CHECK_INTERVAL_SECONDS = 2.0
local SAME_ZONE_FALLBACK_DELAY_SECONDS = 2.5
local POST_LOAD_THANK_YOU_DELAY_SECONDS = 0.8

TravelTracker.TeleportState = TeleportState
TravelTracker.teleportState = TeleportState.IDLE
TravelTracker.arrangedContacts = {}
TravelTracker.pendingTeleport = nil
TravelTracker.castTimeoutTimer = nil
TravelTracker.arrivalTimer = nil
TravelTracker.recentlyCountedGuests = {}
TravelTracker.knownPartyMembers = {}
TravelTracker.pendingArrivalCandidates = {}
TravelTracker.arrivalCheckTicker = nil
TravelTracker.cachedScrollSpellID = nil
TravelTracker.cachedScrollSpellName = nil

local arrangedSubscribers = {}

local function CancelCastTimeoutTimer()
    if TravelTracker.castTimeoutTimer then
        TravelTracker.castTimeoutTimer:Cancel()
        TravelTracker.castTimeoutTimer = nil
    end
end

local function CancelArrivalTimer()
    if TravelTracker.arrivalTimer then
        TravelTracker.arrivalTimer:Cancel()
        TravelTracker.arrivalTimer = nil
    end
end

local function StopArrivalCheckTicker()
    if TravelTracker.arrivalCheckTicker then
        TravelTracker.arrivalCheckTicker:Cancel()
        TravelTracker.arrivalCheckTicker = nil
    end
end

local function ResolveScrollSpellInfo()
    if TravelTracker.cachedScrollSpellID then
        return TravelTracker.cachedScrollSpellID, TravelTracker.cachedScrollSpellName
    end
    local spellName, spellID = nil, nil
    if C_Item and C_Item.GetItemSpell then
        spellName, spellID = C_Item.GetItemSpell(ns.constants.SCROLL_ITEM_ID)
    elseif GetItemSpell then
        spellName, spellID = GetItemSpell(ns.constants.SCROLL_ITEM_ID)
    end
    local safeName = ns.SecretGuards:SafeString(spellName)
    if type(spellID) == "number" and spellID > 0 then
        TravelTracker.cachedScrollSpellID = spellID
    end
    if safeName and safeName ~= "" then
        TravelTracker.cachedScrollSpellName = safeName:lower()
    end
    return TravelTracker.cachedScrollSpellID, TravelTracker.cachedScrollSpellName
end

local function IsScrollOfLiminalPassageSpell(spellID)
    if type(spellID) ~= "number" or spellID <= 0 then
        return false
    end
    local expectedID, expectedName = ResolveScrollSpellInfo()
    if expectedID and spellID == expectedID then
        return true
    end
    local resolvedName = nil
    if C_Spell and C_Spell.GetSpellName then
        resolvedName = ns.SecretGuards:SafeString(C_Spell.GetSpellName(spellID))
    elseif GetSpellInfo then
        resolvedName = ns.SecretGuards:SafeString(GetSpellInfo(spellID))
    end
    if not resolvedName or resolvedName == "" then
        return false
    end
    local lowerName = resolvedName:lower()
    if expectedName and lowerName == expectedName then
        TravelTracker.cachedScrollSpellID = spellID
        return true
    end
    if lowerName:find("liminal passage", 1, true) ~= nil then
        TravelTracker.cachedScrollSpellID = spellID
        return true
    end
    return false
end

local function GetUnitFullAndDisplayName(unitToken)
    if not UnitExists or not UnitExists(unitToken) then
        return nil, nil
    end
    local rawName, rawRealm = nil, nil
    if UnitName then
        rawName, rawRealm = UnitName(unitToken)
    end
    local safeName = ns.SecretGuards:SafeString(rawName)
    local safeRealm = ns.SecretGuards:SafeString(rawRealm)
    if not safeName or safeName == "" then
        return nil, nil
    end
    local fullName = safeName
    if safeRealm and safeRealm ~= "" then
        fullName = safeName .. "-" .. safeRealm
    end
    return fullName, safeName
end

local function IsLocalRestingForTaxi()
    if ns.RestingBeacon and ns.RestingBeacon.IsLocalPlayerResting then
        return ns.RestingBeacon:IsLocalPlayerResting()
    end
    return IsResting and IsResting() == true or false
end

local function GetSafeUnitMapID(unitToken)
    if not C_Map or not C_Map.GetBestMapForUnit then
        return nil
    end
    local rawMapID = C_Map.GetBestMapForUnit(unitToken)
    if ns.SecretGuards:CanRead(rawMapID) and type(rawMapID) == "number" then
        return rawMapID
    end
    return nil
end

local function IsPartyUnitNearLocalPlayer(unitToken)
    if not UnitExists or not UnitExists(unitToken) then
        return false
    end
    if UnitIsVisible and UnitIsVisible(unitToken) == true then
        return true
    end
    local localMapID = GetSafeUnitMapID("player")
    local unitMapID = GetSafeUnitMapID(unitToken)
    if localMapID and unitMapID and localMapID == unitMapID then
        return true
    end
    return false
end

local function PruneExpiredContacts(now)
    local ttl = ns.constants.ARRANGED_CONTACT_TTL_SECONDS
    for normalizedName, entry in pairs(TravelTracker.arrangedContacts) do
        if (now - entry.timestamp) > ttl then
            TravelTracker.arrangedContacts[normalizedName] = nil
        end
    end
end

local function PruneCountedGuests(now)
    local ttl = ns.constants.TAXI_ARRIVAL_DEDUPE_SECONDS
    for normalizedName, countedAt in pairs(TravelTracker.recentlyCountedGuests) do
        if (now - countedAt) > ttl then
            TravelTracker.recentlyCountedGuests[normalizedName] = nil
        end
    end
end

function TravelTracker:SubscribeArrangedStateChanged(callback)
    arrangedSubscribers[callback] = true
end

function TravelTracker:NotifyArrangedStateChanged()
    for callback in pairs(arrangedSubscribers) do
        callback()
    end
end

function TravelTracker:RecordArrangedContact(playerName, innData, contactKind)
    local safeName = ns.SecretGuards:SafeString(playerName)
    if not safeName or safeName == "" then
        return
    end
    local normalized = ns:NormalizePlayerName(safeName)
    if normalized == "" then
        return
    end
    local now = GetTime()
    PruneExpiredContacts(now)
    local displayName = safeName:match("^([^%-]+)") or safeName
    self.arrangedContacts[normalized] = {
        fullName = safeName,
        displayName = displayName,
        innData = innData,
        kind = contactKind or "CONTACT",
        timestamp = now,
    }
    self:NotifyArrangedStateChanged()
end

function TravelTracker:GetArrangedContact(playerName)
    local safeName = ns.SecretGuards:SafeString(playerName)
    if not safeName or safeName == "" then
        return nil
    end
    local normalized = ns:NormalizePlayerName(safeName)
    if normalized == "" then
        return nil
    end
    local entry = self.arrangedContacts[normalized]
    if not entry then
        return nil
    end
    if (GetTime() - entry.timestamp) > ns.constants.ARRANGED_CONTACT_TTL_SECONDS then
        self.arrangedContacts[normalized] = nil
        return nil
    end
    return entry
end

function TravelTracker:ClearArrangedContact(playerName)
    local normalized = ns:NormalizePlayerName(playerName)
    if normalized ~= "" and self.arrangedContacts[normalized] then
        self.arrangedContacts[normalized] = nil
        self:NotifyArrangedStateChanged()
    end
end

function TravelTracker:FindArrangedPartyMember()
    if IsInRaid and IsInRaid() then
        return nil
    end
    local subgroupCount = GetNumSubgroupMembers and GetNumSubgroupMembers() or 0
    if subgroupCount <= 0 then
        return nil
    end
    PruneExpiredContacts(GetTime())

    local bestMatch = nil
    for slotIndex = 1, MAX_PARTY_SLOTS do
        local unitToken = "party" .. tostring(slotIndex)
        local fullName, displayName = GetUnitFullAndDisplayName(unitToken)
        if fullName then
            local contact = self:GetArrangedContact(fullName)
            if contact then
                if not bestMatch or contact.timestamp > bestMatch.contact.timestamp then
                    local _, rawClass = UnitClass(unitToken)
                    local classFilename = ns.SecretGuards:SafeString(rawClass)
                    local isConnected = (not UnitIsConnected) or (UnitIsConnected(unitToken) == true)
                    local restingRecord = ns.RestingBeacon and ns.RestingBeacon:GetPeerStatus(fullName) or nil
                    bestMatch = {
                        unit = unitToken,
                        slotIndex = slotIndex,
                        name = displayName,
                        fullName = fullName,
                        classFilename = classFilename,
                        isConnected = isConnected,
                        isResting = restingRecord ~= nil and restingRecord.isResting == true,
                        restingSubzone = restingRecord and restingRecord.subzone or "",
                        contact = contact,
                    }
                end
            end
        end
    end
    return bestMatch
end

function TravelTracker:ResetTeleportState()
    CancelCastTimeoutTimer()
    CancelArrivalTimer()
    self.teleportState = TeleportState.IDLE
    self.pendingTeleport = nil
end

function TravelTracker:CompleteArrangedTeleport()
    local completed = self.pendingTeleport
    self:ResetTeleportState()
    if not completed then
        return
    end

    self:ClearArrangedContact(completed.fullName)

    if ns.Database:Get("autoThankYouEnabled") and ns.ChatActions then
        ns.ChatActions:SendAutoThankYou(completed.fullName, completed.innData)
    end
end

function TravelTracker:HandleSpellcastSent(unitToken, rawTarget, rawCastGUID, spellID)
    if unitToken ~= "player" then
        return
    end
    if not IsScrollOfLiminalPassageSpell(spellID) then
        return
    end

    local safeTarget = ns.SecretGuards:SafeString(rawTarget)
    local safeCastGUID = ns.SecretGuards:SafeString(rawCastGUID)
    local targetFullName = nil
    local targetInnData = nil

    if safeTarget and safeTarget ~= "" then
        local contact = self:GetArrangedContact(safeTarget)
        if contact then
            targetFullName = contact.fullName
            targetInnData = contact.innData
        elseif ns.SharedScrollsProvider and ns.SharedScrollsProvider.activeTripHostName then
            if ns:NormalizePlayerName(safeTarget) == ns:NormalizePlayerName(ns.SharedScrollsProvider.activeTripHostName) then
                targetFullName = ns.SharedScrollsProvider.activeTripHostName
            end
        end
    else
        local arrangedMember = self:FindArrangedPartyMember()
        if arrangedMember then
            targetFullName = arrangedMember.fullName
            targetInnData = arrangedMember.contact and arrangedMember.contact.innData or nil
        elseif ns.SharedScrollsProvider and ns.SharedScrollsProvider.activeTripHostName then
            targetFullName = ns.SharedScrollsProvider.activeTripHostName
        end
    end

    if not targetFullName then
        return
    end

    self:ResetTeleportState()
    self.teleportState = TeleportState.CASTING_SCROLL
    self.pendingTeleport = {
        fullName = targetFullName,
        innData = targetInnData,
        castGUID = safeCastGUID,
        startedAt = GetTime(),
    }
    self.castTimeoutTimer = C_Timer.NewTimer(ns.constants.SCROLL_CAST_TIMEOUT_SECONDS, function()
        TravelTracker:ResetTeleportState()
    end)
end

function TravelTracker:HandleSpellcastSucceeded(unitToken, rawCastGUID, spellID)
    if unitToken ~= "player" or self.teleportState ~= TeleportState.CASTING_SCROLL then
        return
    end
    local safeCastGUID = ns.SecretGuards:SafeString(rawCastGUID)
    local guidMatches = self.pendingTeleport and self.pendingTeleport.castGUID and safeCastGUID and self.pendingTeleport.castGUID == safeCastGUID
    if not guidMatches and not IsScrollOfLiminalPassageSpell(spellID) then
        return
    end

    self.teleportState = TeleportState.AWAITING_ARRIVAL
    CancelArrivalTimer()
    self.arrivalTimer = C_Timer.NewTimer(SAME_ZONE_FALLBACK_DELAY_SECONDS, function()
        TravelTracker.arrivalTimer = nil
        if TravelTracker.teleportState == TeleportState.AWAITING_ARRIVAL then
            TravelTracker:CompleteArrangedTeleport()
        end
    end)
end

function TravelTracker:HandleSpellcastCanceled(unitToken, rawCastGUID, spellID)
    if unitToken ~= "player" or self.teleportState ~= TeleportState.CASTING_SCROLL then
        return
    end
    local safeCastGUID = ns.SecretGuards:SafeString(rawCastGUID)
    local guidMatches = self.pendingTeleport and self.pendingTeleport.castGUID and safeCastGUID and self.pendingTeleport.castGUID == safeCastGUID
    if guidMatches or IsScrollOfLiminalPassageSpell(spellID) then
        self:ResetTeleportState()
    end
end

function TravelTracker:HandleArrivalWorldEvent()
    if self.teleportState ~= TeleportState.AWAITING_ARRIVAL and self.teleportState ~= TeleportState.CASTING_SCROLL then
        return
    end
    self.teleportState = TeleportState.AWAITING_ARRIVAL
    CancelCastTimeoutTimer()
    CancelArrivalTimer()
    self.arrivalTimer = C_Timer.NewTimer(POST_LOAD_THANK_YOU_DELAY_SECONDS, function()
        TravelTracker.arrivalTimer = nil
        if TravelTracker.teleportState == TeleportState.AWAITING_ARRIVAL then
            TravelTracker:CompleteArrangedTeleport()
        end
    end)
end

function TravelTracker:RecordTaxiGuest(playerName)
    local safeName = ns.SecretGuards:SafeString(playerName)
    if not safeName or safeName == "" then
        return false
    end
    local normalized = ns:NormalizePlayerName(safeName)
    if normalized == "" then
        return false
    end
    local now = GetTime()
    PruneCountedGuests(now)
    if self.recentlyCountedGuests[normalized] then
        return false
    end

    self.recentlyCountedGuests[normalized] = now
    self.pendingArrivalCandidates[normalized] = nil
    ns.Database:IncrementTaxiScore()
    if ns.RestingBeacon and ns.RestingBeacon.HandleLocalStateChanged then
        ns.RestingBeacon:HandleLocalStateChanged()
    end
    return true
end

function TravelTracker:EnsureArrivalCheckTicker()
    if self.arrivalCheckTicker or not next(self.pendingArrivalCandidates) then
        return
    end
    self.arrivalCheckTicker = C_Timer.NewTicker(ARRIVAL_CHECK_INTERVAL_SECONDS, function()
        TravelTracker:EvaluatePartyArrivalCandidates()
    end)
end

function TravelTracker:EvaluatePartyArrivalCandidates()
    if not next(self.pendingArrivalCandidates) then
        StopArrivalCheckTicker()
        return
    end

    if (IsInRaid and IsInRaid()) or not IsLocalRestingForTaxi() then
        local now = GetTime()
        for normalizedName, candidate in pairs(self.pendingArrivalCandidates) do
            if (now - candidate.joinedAt) > ns.constants.TAXI_PARTY_ARRIVAL_WINDOW_SECONDS then
                self.pendingArrivalCandidates[normalizedName] = nil
            end
        end
        if not next(self.pendingArrivalCandidates) then
            StopArrivalCheckTicker()
        end
        return
    end

    local now = GetTime()
    local activeUnitByNormalized = {}
    for slotIndex = 1, MAX_PARTY_SLOTS do
        local unitToken = "party" .. tostring(slotIndex)
        local fullName = GetUnitFullAndDisplayName(unitToken)
        if fullName then
            activeUnitByNormalized[ns:NormalizePlayerName(fullName)] = {
                unit = unitToken,
                fullName = fullName,
            }
        end
    end

    for normalizedName, candidate in pairs(self.pendingArrivalCandidates) do
        local active = activeUnitByNormalized[normalizedName]
        if not active or (now - candidate.joinedAt) > ns.constants.TAXI_PARTY_ARRIVAL_WINDOW_SECONDS then
            self.pendingArrivalCandidates[normalizedName] = nil
        elseif IsPartyUnitNearLocalPlayer(active.unit) then
            self:RecordTaxiGuest(active.fullName)
        end
    end

    if not next(self.pendingArrivalCandidates) then
        StopArrivalCheckTicker()
    end
end

function TravelTracker:HandlePartyRosterChanged()
    local currentMembers = {}
    if not (IsInRaid and IsInRaid()) then
        local now = GetTime()
        local isResting = IsLocalRestingForTaxi()
        for slotIndex = 1, MAX_PARTY_SLOTS do
            local unitToken = "party" .. tostring(slotIndex)
            local fullName = GetUnitFullAndDisplayName(unitToken)
            if fullName then
                local normalized = ns:NormalizePlayerName(fullName)
                currentMembers[normalized] = true
                if not self.knownPartyMembers[normalized] and isResting and not IsPartyUnitNearLocalPlayer(unitToken) then
                    self.pendingArrivalCandidates[normalized] = {
                        fullName = fullName,
                        joinedAt = now,
                    }
                end
            end
        end
    end

    for normalizedName in pairs(self.pendingArrivalCandidates) do
        if not currentMembers[normalizedName] then
            self.pendingArrivalCandidates[normalizedName] = nil
        end
    end

    self.knownPartyMembers = currentMembers
    if next(self.pendingArrivalCandidates) then
        self:EnsureArrivalCheckTicker()
        self:EvaluatePartyArrivalCandidates()
    else
        StopArrivalCheckTicker()
    end

    self:NotifyArrangedStateChanged()
end

function TravelTracker:OnInitialize()
    ns.Events:RegisterEvent("UNIT_SPELLCAST_SENT", function(_, unitToken, target, castGUID, spellID)
        TravelTracker:HandleSpellcastSent(unitToken, target, castGUID, spellID)
    end)

    ns.Events:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(_, unitToken, castGUID, spellID)
        TravelTracker:HandleSpellcastSucceeded(unitToken, castGUID, spellID)
    end)

    ns.Events:RegisterEvent("UNIT_SPELLCAST_FAILED", function(_, unitToken, castGUID, spellID)
        TravelTracker:HandleSpellcastCanceled(unitToken, castGUID, spellID)
    end)

    ns.Events:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED", function(_, unitToken, castGUID, spellID)
        TravelTracker:HandleSpellcastCanceled(unitToken, castGUID, spellID)
    end)

    ns.Events:RegisterEvent("ZONE_CHANGED_NEW_AREA", function()
        TravelTracker:HandleArrivalWorldEvent()
        TravelTracker:EvaluatePartyArrivalCandidates()
    end)

    ns.Events:RegisterEvent("PLAYER_ENTERING_WORLD", function()
        TravelTracker:HandleArrivalWorldEvent()
        TravelTracker:HandlePartyRosterChanged()
    end)

    ns.Events:RegisterEvent("GROUP_ROSTER_UPDATE", function()
        TravelTracker:HandlePartyRosterChanged()
    end)

    ns.Events:RegisterEvent("UNIT_PHASE", function()
        TravelTracker:EvaluatePartyArrivalCandidates()
    end)

    ns.Events:RegisterEvent("PLAYER_UPDATE_RESTING", function()
        TravelTracker:EvaluatePartyArrivalCandidates()
        TravelTracker:NotifyArrangedStateChanged()
    end)
end
