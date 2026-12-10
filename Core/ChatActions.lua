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

function ChatActions:OpenEmptyWhisper(playerName)
    if type(playerName) ~= "string" or playerName == "" then
        return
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
    local openChat = GetOpenChatFunc()
    if not openChat then
        return
    end
    local message = self:FormatPresetMessage(ns.Database:Get("presetWhisper"), playerName, innData)
    openChat("/w " .. playerName .. " " .. message)
end
