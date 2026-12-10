local _, ns = ...

local PlayerActionMenu = ns:RegisterModule("PlayerActionMenu")

function PlayerActionMenu:Show(anchorFrame, playerEntry, innData)
    if not anchorFrame or not playerEntry then
        return
    end
    if not MenuUtil or not MenuUtil.CreateContextMenu then
        return
    end

    MenuUtil.CreateContextMenu(anchorFrame, function(_, rootDescription)
        local titleText = playerEntry.displayName or playerEntry.name or "Player"
        if playerEntry.classFilename and C_ClassColor and C_ClassColor.GetClassColor then
            local classColor = C_ClassColor.GetClassColor(playerEntry.classFilename)
            if classColor then
                titleText = classColor:WrapTextInColorCode(titleText)
            end
        end

        rootDescription:CreateTitle(titleText)

        rootDescription:CreateButton("Whisper", function()
            ns.ChatActions:OpenEmptyWhisper(playerEntry.name)
        end)

        rootDescription:CreateButton("Preset Whisper", function()
            ns.ChatActions:OpenPresetWhisper(playerEntry.name, innData)
        end)

        rootDescription:CreateButton("Invite", function()
            ns.GroupActions:InviteOrRequest(playerEntry)
        end)
    end)
end
