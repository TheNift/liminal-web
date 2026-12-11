local _, ns = ...

local ChatActions = ns:RegisterModule("ChatActions")

local function GetSendTellFunc()
    if ChatFrameUtil and ChatFrameUtil.SendTell then
        return ChatFrameUtil.SendTell
    end
    return _G.ChatFrame_SendTell
end

local function GetOpenChatFunc()
    if ChatFrameUtil and ChatFrameUtil.OpenChat then
        return ChatFrameUtil.OpenChat
    end
    return _G.ChatFrame_OpenChat
end

local function GetSendChatMessageFunc()
    if C_ChatInfo and C_ChatInfo.SendChatMessage then
        return C_ChatInfo.SendChatMessage
    end
    return rawget(_G, "SendChatMessage")
end

local function IsChatLockedDown()
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        return true
    end
    return false
end

function ChatActions:FormatPresetMessage(template, playerName, innData)
    local rawTemplate = template or ns.Database:Get("presetWhisper") or ""
    local innName = (innData and innData.name) or ""
    local zoneName = (innData and innData.zoneName) or ""
    local shortPlayer = (playerName and playerName:match("^([^%-]+)")) or (playerName or "")

    local formatted = rawTemplate
    formatted = formatted:gsub("{inn}", innName)
    formatted = formatted:gsub("{zone}", zoneName)
    formatted = formatted:gsub("{player}", shortPlayer)

    if #formatted > ns.constants.MAX_CHAT_LENGTH then
        formatted = formatted:sub(1, ns.constants.MAX_CHAT_LENGTH)
    end
    return formatted
end

function ChatActions:OpenEmptyWhisper(playerName, innData)
    if type(playerName) ~= "string" or playerName == "" then
        return
    end
    if ns.TravelTracker then
        ns.TravelTracker:RecordArrangedContact(playerName, innData, "WHISPER")
    end
    local sendTell = GetSendTellFunc()
    if sendTell then
        sendTell(playerName)
    end
end

function ChatActions:OpenPresetWhisper(playerName, innData)
    if type(playerName) ~= "string" or playerName == "" then
        return
    end
    if ns.TravelTracker then
        ns.TravelTracker:RecordArrangedContact(playerName, innData, "WHISPER")
    end
    local openChat = GetOpenChatFunc()
    if not openChat then
        return
    end
    local message = self:FormatPresetMessage(ns.Database:Get("presetWhisper"), playerName, innData)
    openChat("/w " .. playerName .. " " .. message)
end

function ChatActions:SendAutoThankYou(playerName, innData)
    if type(playerName) ~= "string" or playerName == "" then
        return false
    end
    if IsChatLockedDown() then
        return false
    end
    local template = ns.Database:Get("autoThankYouMessage") or ""
    local trimmed = template:gsub("^%s+", ""):gsub("%s+$", "")
    if trimmed == "" then
        return false
    end
    local message = self:FormatPresetMessage(trimmed, playerName, innData)
    if message == "" then
        return false
    end
    local sendChat = GetSendChatMessageFunc()
    if not sendChat then
        return false
    end
    local ok = pcall(sendChat, message, "WHISPER", nil, playerName)
    return ok == true
end
