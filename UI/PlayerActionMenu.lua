local _, ns = ...

local PlayerActionMenu = ns:RegisterModule("PlayerActionMenu")

local MenuState = {
    CLOSED = "CLOSED",
    OPEN = "OPEN",
}

PlayerActionMenu.MenuState = MenuState
PlayerActionMenu.state = MenuState.CLOSED
PlayerActionMenu.activeMenu = nil

local closedListeners = {}

function PlayerActionMenu:SubscribeClosed(callback)
    closedListeners[callback] = true
end

function PlayerActionMenu:NotifyClosed()
    for callback in pairs(closedListeners) do
        callback()
    end
end

function PlayerActionMenu:IsOpen()
    if self.state ~= MenuState.OPEN then
        return false
    end
    if Menu and Menu.GetManager then
        local manager = Menu.GetManager()
        if manager and manager.IsAnyMenuOpen and not manager:IsAnyMenuOpen() then
            self.state = MenuState.CLOSED
            self.activeMenu = nil
            return false
        end
    end
    return true
end

function PlayerActionMenu:Close()
    if self.state == MenuState.CLOSED and not self.activeMenu then
        return
    end
    local menu = self.activeMenu
    self.activeMenu = nil
    self.state = MenuState.CLOSED
    if menu then
        if menu.Close then
            menu:Close()
        elseif Menu and Menu.GetManager then
            local manager = Menu.GetManager()
            if manager and manager.CloseMenu then
                manager:CloseMenu(menu)
            elseif manager and manager.GetOpenMenu and manager:GetOpenMenu() == menu and manager.CloseMenus then
                manager:CloseMenus()
            end
        end
    end
    self:NotifyClosed()
end

function PlayerActionMenu:Show(anchorFrame, playerEntry, innData)
    if not anchorFrame or not playerEntry then
        return
    end
    if not MenuUtil or not MenuUtil.CreateContextMenu then
        return
    end

    if GameTooltip and GameTooltip:IsShown() then
        GameTooltip:Hide()
    end

    local menu = MenuUtil.CreateContextMenu(anchorFrame, function(_, rootDescription)
        local titleText = playerEntry.displayName or playerEntry.name or "Player"
        if playerEntry.classFilename and C_ClassColor and C_ClassColor.GetClassColor then
            local classColor = C_ClassColor.GetClassColor(playerEntry.classFilename)
            if classColor then
                titleText = classColor:WrapTextInColorCode(titleText)
            end
        end

        rootDescription:CreateTitle(titleText)

        if playerEntry.taxiScore ~= nil then
            rootDescription:CreateTitle("|cffffd100Taxi Score: " .. tostring(playerEntry.taxiScore) .. "|r")
        end

        if playerEntry.isSharedNetworkHost and ns.SharedScrollsProvider and ns.SharedScrollsProvider:IsAvailable() then
            rootDescription:CreateButton("Request Auto-Invite", function()
                ns.SharedScrollsProvider:RequestAutoInvite(playerEntry, innData)
            end)
        end

        rootDescription:CreateButton("Whisper", function()
            ns.ChatActions:OpenEmptyWhisper(playerEntry.name, innData)
        end)

        rootDescription:CreateButton("Preset Whisper", function()
            ns.ChatActions:OpenPresetWhisper(playerEntry.name, innData)
        end)

        rootDescription:CreateButton("Invite", function()
            ns.GroupActions:InviteOrRequest(playerEntry, innData)
        end)
    end)

    if menu then
        self.activeMenu = menu
        self.state = MenuState.OPEN
        if menu.SetClosedCallback then
            menu:SetClosedCallback(function()
                if PlayerActionMenu.activeMenu == menu then
                    PlayerActionMenu.activeMenu = nil
                    PlayerActionMenu.state = MenuState.CLOSED
                    PlayerActionMenu:NotifyClosed()
                end
            end)
        end
    else
        self.activeMenu = nil
        self.state = MenuState.CLOSED
    end
end
