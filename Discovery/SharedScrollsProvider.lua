local _, ns = ...

local SharedScrollsProvider = ns:RegisterModule("SharedScrollsProvider")

local NetworkState = {
    UNAVAILABLE = "UNAVAILABLE",
    IDLE = "IDLE",
    CONNECTED = "CONNECTED",
}

local AskState = {
    IDLE = "IDLE",
    ASKING = "ASKING",
    INVITED = "INVITED",
}

local LIB_NAME = "LibSharedScrollsNetwork-3.0"
local SPARE_CHAT_SLOTS = 2
local EXPECTED_INVITE_TIMEOUT_SECONDS = 15

local ANSWER_NO_MESSAGES = {
    closed = "stopped hosting.",
    rest = "is no longer resting at an inn or city.",
    combat = "is currently in combat.",
    busy = "is currently busy.",
    no = "declined the teleport request.",
    noanswer = "did not respond in time.",
    offline = "is offline.",
    unlisted = "is no longer listed on the Shared Scrolls Network.",
}

local ASK_ERROR_MESSAGES = {
    notlisted = "That player is no longer listed on the Shared Scrolls Network.",
    asking = "Already waiting for an auto-invite response.",
    notmage = "Only Mages can request a Scroll of Liminal Passage auto-invite.",
}

SharedScrollsProvider.id = "shared_scrolls"
SharedScrollsProvider.NetworkState = NetworkState
SharedScrollsProvider.AskState = AskState
SharedScrollsProvider.networkState = NetworkState.UNAVAILABLE
SharedScrollsProvider.askState = AskState.IDLE
SharedScrollsProvider.lib = nil
SharedScrollsProvider.bound = false
SharedScrollsProvider.pendingHostName = nil
SharedScrollsProvider.pendingHostNormalized = nil
SharedScrollsProvider.expectedInviterNormalized = nil
SharedScrollsProvider.activeTripHostName = nil
SharedScrollsProvider.inviteWaitTimer = nil

local hostsSubscribers = {}
local listingSubscribers = {}

local function PrintStatusMessage(text)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffLiminal Web:|r " .. text)
    end
end

local function CancelInviteWaitTimer()
    if SharedScrollsProvider.inviteWaitTimer then
        SharedScrollsProvider.inviteWaitTimer:Cancel()
        SharedScrollsProvider.inviteWaitTimer = nil
    end
end

local function ResetAskState()
    CancelInviteWaitTimer()
    SharedScrollsProvider.askState = AskState.IDLE
    SharedScrollsProvider.pendingHostName = nil
    SharedScrollsProvider.pendingHostNormalized = nil
    SharedScrollsProvider.expectedInviterNormalized = nil
end

local function ResolveLocalizedClassName(classFilename)
    if type(classFilename) ~= "string" or classFilename == "" then
        return ""
    end
    if LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFilename] then
        return LOCALIZED_CLASS_NAMES_MALE[classFilename]
    end
    return classFilename:sub(1, 1):upper() .. classFilename:sub(2):lower()
end

local function IsHostMatchingInn(host, innData)
    if not host or not innData then
        return false
    end
    if host.map and innData.mapID and host.map == innData.mapID then
        return true
    end
    local hostZone = type(host.zone) == "string" and host.zone:lower() or ""
    local innZone = type(innData.zoneName) == "string" and innData.zoneName:lower() or ""
    if hostZone ~= "" and innZone ~= "" and hostZone == innZone then
        return true
    end
    return false
end

local function IsHostSubzoneMatchingInn(host, innData)
    if not host or not innData then
        return false
    end
    local hostSubzone = type(host.subzone) == "string" and host.subzone:lower() or ""
    local innName = type(innData.name) == "string" and innData.name:lower() or ""
    if hostSubzone == "" or innName == "" then
        return false
    end
    return hostSubzone == innName or hostSubzone:find(innName, 1, true) ~= nil
end

function SharedScrollsProvider:SubscribeHostsChanged(callback)
    hostsSubscribers[callback] = true
end

function SharedScrollsProvider:SubscribeListingChanged(callback)
    listingSubscribers[callback] = true
end

function SharedScrollsProvider:NotifyHostsChanged()
    for callback in pairs(hostsSubscribers) do
        callback()
    end
end

function SharedScrollsProvider:NotifyListingChanged(isListed, reason)
    for callback in pairs(listingSubscribers) do
        callback(isListed, reason)
    end
end

function SharedScrollsProvider:BindLibrary()
    if self.bound and self.lib then
        return true
    end
    local libStub = rawget(_G, "LibStub")
    if not libStub then
        return false
    end
    local ok, lib = pcall(libStub, LIB_NAME, true)
    if not ok or type(lib) ~= "table" then
        return false
    end

    self.lib = lib
    self.bound = true

    if lib.SetSpareSlots then
        pcall(lib.SetSpareSlots, lib, SPARE_CHAT_SLOTS)
    end

    if lib.RegisterCallback then
        lib.RegisterCallback(self, "HostsChanged", function()
            SharedScrollsProvider:NotifyHostsChanged()
        end)

        lib.RegisterCallback(self, "ConnectionChanged", function(_, connected)
            if connected then
                SharedScrollsProvider.networkState = NetworkState.CONNECTED
            else
                SharedScrollsProvider.networkState = NetworkState.IDLE
            end
        end)

        lib.RegisterCallback(self, "ListingChanged", function(_, isListed, reason)
            SharedScrollsProvider:NotifyListingChanged(isListed, reason)
        end)

        lib.RegisterCallback(self, "Coming", function(_, mageName)
            local displayName = ns.SecretGuards:SafeString(mageName) or "A Mage"
            if ns.TravelTracker and mageName then
                ns.TravelTracker:RecordTaxiGuest(mageName)
            end
            PrintStatusMessage(displayName .. " requested a teleport (party invite sent).")
        end)

        lib.RegisterCallback(self, "Answered", function(_, hostName, accepted, detail)
            SharedScrollsProvider:HandleAnswered(hostName, accepted, detail)
        end)
    end

    if lib.IsConnected then
        local connectedOk, isConnected = pcall(lib.IsConnected, lib)
        if connectedOk and isConnected then
            self.networkState = NetworkState.CONNECTED
        else
            self.networkState = NetworkState.IDLE
        end
    else
        self.networkState = NetworkState.IDLE
    end

    return true
end

function SharedScrollsProvider:IsAvailable()
    if not self.bound then
        self:BindLibrary()
    end
    return self.lib ~= nil
end

function SharedScrollsProvider:SyncHostingSetting()
    if not self:IsAvailable() then
        return false
    end
    local enabled = ns.Database:Get("hostOnSharedNetwork") == true
    if self.lib.SetOpen then
        pcall(self.lib.SetOpen, self.lib, enabled)
    end
    return enabled
end

function SharedScrollsProvider:SetHostingEnabled(enabled)
    if not self:IsAvailable() then
        return false
    end
    if self.lib.SetOpen then
        pcall(self.lib.SetOpen, self.lib, enabled == true)
    end
    return true
end

function SharedScrollsProvider:GetListingStatus()
    if not self:IsAvailable() or not self.lib.ListingStatus then
        return false, "unavailable"
    end
    local ok, isListed, reason = pcall(self.lib.ListingStatus, self.lib)
    if not ok then
        return false, "unavailable"
    end
    return isListed == true, reason
end

function SharedScrollsProvider:HandleWindowStateChanged(snapshot)
    if not self:IsAvailable() then
        return
    end
    local PanelState = ns.WindowStateMachine.PanelState
    if snapshot.windowState == PanelState.OPEN then
        if self.lib.Refresh then
            pcall(self.lib.Refresh, self.lib, false, self)
        end
    else
        if self.lib.Release then
            pcall(self.lib.Release, self.lib, self)
        end
    end
end

function SharedScrollsProvider:GetHostsForInn(innData)
    if not innData or not self:IsAvailable() or not self.lib.GetHosts then
        return {}
    end
    local ok, hosts = pcall(self.lib.GetHosts, self.lib)
    if not ok or type(hosts) ~= "table" then
        return {}
    end

    local selfNormalized = ns:NormalizePlayerName(UnitName("player") or "")
    local results = {}

    for _, host in ipairs(hosts) do
        if IsHostMatchingInn(host, innData) then
            local fullName = ns.SecretGuards:SafeString(host.full or host.name)
            local shortName = ns.SecretGuards:SafeString(host.name) or (fullName and (fullName:match("^([^%-]+)") or fullName))
            if fullName and fullName ~= "" then
                local normalized = ns:NormalizePlayerName(fullName)
                if normalized ~= selfNormalized then
                    local classFilename = ns.SecretGuards:SafeString(host.class) or "MAGE"
                    local zoneName = ns.SecretGuards:SafeString(host.zone) or innData.zoneName or ""
                    local subzoneName = ns.SecretGuards:SafeString(host.subzone) or ""
                    table.insert(results, {
                        name = fullName,
                        displayName = shortName or fullName,
                        level = tonumber(host.level) or 0,
                        className = ResolveLocalizedClassName(classFilename),
                        classFilename = classFilename,
                        guild = "",
                        area = zoneName,
                        guid = ns.GroupActions:ResolveSocialGUID(fullName),
                        source = self.id,
                        isResting = true,
                        restingSubzone = subzoneName,
                        hasAddonBeacon = true,
                        isSharedNetworkHost = true,
                        sharedHostName = fullName,
                        matchesSelectedInn = IsHostSubzoneMatchingInn(host, innData),
                        taxiScore = nil,
                    })
                end
            end
        end
    end

    return results
end

function SharedScrollsProvider:HandleAnswered(hostName, accepted, detail)
    local safeHost = ns.SecretGuards:SafeString(hostName) or self.pendingHostName or "Host"
    local normalizedHost = ns:NormalizePlayerName(safeHost)
    if self.pendingHostNormalized and normalizedHost ~= "" and normalizedHost ~= self.pendingHostNormalized then
        return
    end

    if accepted then
        local inviterName = ns.SecretGuards:SafeString(detail) or safeHost
        self.askState = AskState.INVITED
        self.expectedInviterNormalized = ns:NormalizePlayerName(inviterName)
        self.activeTripHostName = self.pendingHostName or safeHost
        CancelInviteWaitTimer()
        self.inviteWaitTimer = C_Timer.NewTimer(EXPECTED_INVITE_TIMEOUT_SECONDS, function()
            ResetAskState()
        end)
        PrintStatusMessage(safeHost .. " accepted your teleport request. Party invite incoming!")
    else
        local reasonText = ANSWER_NO_MESSAGES[detail] or "could not invite right now."
        ResetAskState()
        PrintStatusMessage(safeHost .. " " .. reasonText)
    end
end

function SharedScrollsProvider:RequestAutoInvite(playerEntry, innData)
    if not self:IsAvailable() or not self.lib.Ask then
        return false
    end
    local targetName = type(playerEntry) == "table" and (playerEntry.sharedHostName or playerEntry.name) or playerEntry
    if type(targetName) ~= "string" or targetName == "" then
        return false
    end

    local ok, askAccepted, reason = pcall(self.lib.Ask, self.lib, targetName)
    if not ok then
        return false
    end
    if not askAccepted then
        PrintStatusMessage(ASK_ERROR_MESSAGES[reason] or "Could not request auto-invite.")
        return false
    end

    ResetAskState()
    self.askState = AskState.ASKING
    self.pendingHostName = targetName
    self.pendingHostNormalized = ns:NormalizePlayerName(targetName)
    if ns.TravelTracker then
        ns.TravelTracker:RecordArrangedContact(targetName, innData, "AUTO_INVITE")
    end
    local displayName = (type(playerEntry) == "table" and playerEntry.displayName) or targetName
    PrintStatusMessage("Requested auto-invite from " .. displayName .. "...")
    return true
end

function SharedScrollsProvider.HandlePartyInviteRequest(_, inviterName)
    if SharedScrollsProvider.askState ~= AskState.INVITED then
        return
    end
    if not SharedScrollsProvider.expectedInviterNormalized then
        return
    end
    local safeInviter = ns.SecretGuards:SafeString(inviterName)
    if not safeInviter then
        return
    end
    if ns:NormalizePlayerName(safeInviter) ~= SharedScrollsProvider.expectedInviterNormalized then
        return
    end
    if AcceptGroup then
        pcall(AcceptGroup)
    end
end

function SharedScrollsProvider.HandleGroupRosterUpdate()
    if SharedScrollsProvider.askState == AskState.INVITED and IsInGroup and IsInGroup() then
        if StaticPopup_Hide then
            StaticPopup_Hide("PARTY_INVITE")
        end
        ResetAskState()
    end
end

function SharedScrollsProvider.HandleZoneChanged()
    if SharedScrollsProvider.activeTripHostName and SharedScrollsProvider.lib and SharedScrollsProvider.lib.Arrived then
        if IsInGroup and IsInGroup() then
            local hostName = SharedScrollsProvider.activeTripHostName
            SharedScrollsProvider.activeTripHostName = nil
            pcall(SharedScrollsProvider.lib.Arrived, SharedScrollsProvider.lib, hostName)
        else
            SharedScrollsProvider.activeTripHostName = nil
        end
    end
end

function SharedScrollsProvider:OnInitialize()
    ns.WindowStateMachine:Subscribe(function(snapshot)
        SharedScrollsProvider:HandleWindowStateChanged(snapshot)
    end)

    ns.Events:RegisterEvent("PARTY_INVITE_REQUEST", SharedScrollsProvider.HandlePartyInviteRequest)
    ns.Events:RegisterEvent("GROUP_ROSTER_UPDATE", SharedScrollsProvider.HandleGroupRosterUpdate)
    ns.Events:RegisterEvent("ZONE_CHANGED_NEW_AREA", SharedScrollsProvider.HandleZoneChanged)
end

function SharedScrollsProvider:OnEnable()
    if self:BindLibrary() then
        self:SyncHostingSetting()
    end
end
