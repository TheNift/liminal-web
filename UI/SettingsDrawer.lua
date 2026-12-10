local _, ns = ...

local SettingsDrawer = ns:RegisterModule("SettingsDrawer")

local DRAWER_WIDTH = 286
local DRAWER_HEIGHT_INSTALLED = 546
local DRAWER_HEIGHT_WITH_LINK = 590
local SHARED_SCROLLS_URL = "https://www.curseforge.com/wow/addons/libsharedscrollsnetwork"

local KeybindCaptureState = {
    IDLE = "IDLE",
    CAPTURING = "CAPTURING",
}

local MODIFIER_KEYS = {
    LSHIFT = true,
    RSHIFT = true,
    LCTRL = true,
    RCTRL = true,
    LALT = true,
    RALT = true,
    LMETA = true,
    RMETA = true,
}

local LISTING_REASON_LABELS = {
    off = "Hosting is off.",
    owncode = "Paused while another hosting mode is active.",
    notresting = "Waiting until you are resting at an inn or capital city.",
    finder = "Paused while listed in Group Finder.",
    full = "Paused because your party is full or you are not party leader.",
    unavailable = "Requires optional addon LibSharedScrollsNetwork-3.0.",
}

SettingsDrawer.frame = nil
SettingsDrawer.captureState = KeybindCaptureState.IDLE

local function BuildModifiedKeyString(key)
    local parts = {}
    if IsAltKeyDown() then
        table.insert(parts, "ALT")
    end
    if IsControlKeyDown() then
        table.insert(parts, "CTRL")
    end
    if IsShiftKeyDown() then
        table.insert(parts, "SHIFT")
    end
    table.insert(parts, key)
    return table.concat(parts, "-")
end

local function CreateCheckbox(parent, label, tooltipText, yOffset, dbKey, onChanged)
    local checkbox = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    checkbox:SetSize(24, 24)
    checkbox:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, yOffset)

    local text = checkbox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", checkbox, "RIGHT", 4, 0)
    text:SetText(label)
    checkbox.LabelText = text

    checkbox:SetScript("OnClick", function(self)
        local checked = self:GetChecked() and true or false
        ns.Database:Set(dbKey, checked)
        if onChanged then
            onChanged(checked)
        end
    end)

    if tooltipText then
        checkbox:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label, 1, 0.82, 0)
            GameTooltip:AddLine(tooltipText, 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        checkbox:SetScript("OnLeave", function(self)
            if GameTooltip:GetOwner() == self then
                GameTooltip:Hide()
            end
        end)
    end

    return checkbox
end

function SettingsDrawer:SetKeybindCaptureState(nextState)
    if nextState == KeybindCaptureState.CAPTURING and InCombatLockdown() then
        nextState = KeybindCaptureState.IDLE
    end
    self.captureState = nextState
    if not self.frame or not self.frame.KeybindButton then
        return
    end
    local button = self.frame.KeybindButton
    if nextState == KeybindCaptureState.CAPTURING then
        button:SetText("Press a key... (Esc cancels)")
        button:EnableKeyboard(true)
        if not InCombatLockdown() then
            button:SetPropagateKeyboardInput(false)
        end
    else
        button:EnableKeyboard(false)
        if not InCombatLockdown() then
            button:SetPropagateKeyboardInput(true)
        end
        self:RefreshKeybindLabel()
    end
end

function SettingsDrawer:ClearTransientState()
    self:SetKeybindCaptureState(KeybindCaptureState.IDLE)
    if not self.frame then
        return
    end
    if self.frame.PresetEditBox then
        self.frame.PresetEditBox:ClearFocus()
    end
    if self.frame.SharedLibLinkBox then
        self.frame.SharedLibLinkBox:ClearFocus()
    end
    if self.frame.DefaultMapDropdown and self.frame.DefaultMapDropdown.CloseMenu then
        self.frame.DefaultMapDropdown:CloseMenu()
    end
end

function SettingsDrawer:RefreshKeybindLabel()
    if not self.frame or not self.frame.KeybindButton then
        return
    end
    if self.captureState == KeybindCaptureState.CAPTURING then
        return
    end
    local boundKey = GetBindingKey(ns.constants.BINDING_COMMAND)
    self.frame.KeybindButton:SetText(boundKey or "Not Bound")
end

function SettingsDrawer:ApplyKeybind(newKey)
    if InCombatLockdown() then
        self:SetKeybindCaptureState(KeybindCaptureState.IDLE)
        return
    end
    local existingPrimary, existingSecondary = GetBindingKey(ns.constants.BINDING_COMMAND)
    if existingPrimary then
        SetBinding(existingPrimary)
    end
    if existingSecondary then
        SetBinding(existingSecondary)
    end
    if newKey and newKey ~= "" then
        SetBinding(newKey, ns.constants.BINDING_COMMAND)
    end
    SaveBindings(GetCurrentBindingSet())
    self:SetKeybindCaptureState(KeybindCaptureState.IDLE)
end

function SettingsDrawer:UpdateCharCount(text)
    if not self.frame or not self.frame.CharCountText then
        return
    end
    local length = #(text or "")
    local limit = ns.constants.MAX_CHAT_LENGTH
    self.frame.CharCountText:SetText(string.format("%d / %d", length, limit))
    if length >= limit then
        self.frame.CharCountText:SetTextColor(1, 0.3, 0.3)
    else
        self.frame.CharCountText:SetTextColor(0.7, 0.7, 0.7)
    end
end

function SettingsDrawer:RefreshSharedLibraryStatus(sharedAvailable)
    if not self.frame or not self.frame.SharedLibStatusText then
        return
    end
    if sharedAvailable then
        self.frame.SharedLibStatusText:SetText("|cff33ff59LibSharedScrollsNetwork-3.0 detected|r")
        self.frame.SharedLibLinkBox:ClearFocus()
        self.frame.SharedLibLinkBox:Hide()
        self.frame.SharedLibCopyHint:Hide()
        self.frame:SetHeight(DRAWER_HEIGHT_INSTALLED)
    else
        self.frame.SharedLibStatusText:SetText("|cffffcc66LibSharedScrollsNetwork-3.0 not installed|r")
        if self.frame.SharedLibLinkBox:GetText() ~= SHARED_SCROLLS_URL then
            self.frame.SharedLibLinkBox:SetText(SHARED_SCROLLS_URL)
        end
        self.frame.SharedLibLinkBox:SetCursorPosition(0)
        self.frame.SharedLibLinkBox:Show()
        self.frame.SharedLibCopyHint:Show()
        self.frame:SetHeight(DRAWER_HEIGHT_WITH_LINK)
    end
end

function SettingsDrawer:RefreshControls()
    if not self.frame then
        return
    end
    local preset = ns.Database:Get("presetWhisper") or ""
    if self.frame.PresetEditBox:GetText() ~= preset then
        self.frame.PresetEditBox:SetText(preset)
    end
    self:UpdateCharCount(preset)
    self:RefreshKeybindLabel()

    self.frame.MagesOnlyCheck:SetChecked(ns.Database:Get("magesOnly"))
    self.frame.HideOpposingCheck:SetChecked(ns.Database:Get("hideOpposingFactionInns"))
    self.frame.ExcludeSelfCheck:SetChecked(ns.Database:Get("excludeSelf"))
    self.frame.ShowStatusCheck:SetChecked(ns.Database:Get("showStatusBadges"))
    self.frame.ShowMinimapCheck:SetChecked(ns.Database:Get("showMinimapButton"))

    local sharedAvailable = ns.SharedScrollsProvider ~= nil and ns.SharedScrollsProvider:IsAvailable()
    self.frame.HostSharedNetworkCheck:SetChecked(ns.Database:Get("hostOnSharedNetwork"))
    if sharedAvailable then
        self.frame.HostSharedNetworkCheck:Enable()
        self.frame.HostSharedNetworkCheck.LabelText:SetTextColor(1, 1, 1)
    else
        self.frame.HostSharedNetworkCheck:Disable()
        self.frame.HostSharedNetworkCheck.LabelText:SetTextColor(0.5, 0.5, 0.5)
    end
    self:RefreshSharedLibraryStatus(sharedAvailable)

    if self.frame.DefaultMapDropdown and self.frame.DefaultMapDropdown.Update then
        self.frame.DefaultMapDropdown:Update()
    end
end

function SettingsDrawer:Build(parentFrame)
    if self.frame then
        return self.frame
    end

    local frame = CreateFrame("Frame", "LiminalWebSettingsDrawer", parentFrame, "ButtonFrameTemplate")
    frame:SetSize(DRAWER_WIDTH, DRAWER_HEIGHT_WITH_LINK)
    frame:SetPoint("TOPLEFT", parentFrame, "TOPRIGHT", 4, 0)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:Hide()

    if ButtonFrameTemplate_HidePortrait then
        ButtonFrameTemplate_HidePortrait(frame)
    end
    if ButtonFrameTemplate_HideButtonBar then
        ButtonFrameTemplate_HideButtonBar(frame)
    end
    if ButtonFrameTemplate_HideAttic then
        ButtonFrameTemplate_HideAttic(frame)
    end

    if frame.Inset then
        frame.Inset:ClearAllPoints()
        frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -26)
        frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 6)
    end

    local titleText = (frame.TitleContainer and frame.TitleContainer.TitleText) or frame.TitleText
    if titleText then
        titleText:SetText("Settings")
    end

    if frame.CloseButton then
        frame.CloseButton:SetScript("OnClick", function()
            ns.WindowStateMachine:CloseSettings()
        end)
    end

    local content = frame.Inset or frame

    local presetHeading = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    presetHeading:SetPoint("TOPLEFT", content, "TOPLEFT", 14, -14)
    presetHeading:SetText("Preset Whisper Message")

    local charCount = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    charCount:SetPoint("TOPRIGHT", content, "TOPRIGHT", -14, -15)
    frame.CharCountText = charCount

    local presetInputFrame = CreateFrame("ScrollFrame", "LiminalWebPresetInput", content, "InputScrollFrameTemplate")
    presetInputFrame:SetSize(DRAWER_WIDTH - 42, 74)
    presetInputFrame:SetPoint("TOPLEFT", presetHeading, "BOTTOMLEFT", 2, -6)
    presetInputFrame.maxLetters = ns.constants.MAX_CHAT_LENGTH
    presetInputFrame.instructions = "Enter whisper message..."
    presetInputFrame.hideCharCount = true
    if presetInputFrame.CharCount then
        presetInputFrame.CharCount:Hide()
    end

    local editBox = presetInputFrame.EditBox
    if editBox.Instructions then
        editBox.Instructions:SetText("Enter whisper message...")
    end
    editBox:SetWidth(DRAWER_WIDTH - 58)
    editBox:SetMaxLetters(ns.constants.MAX_CHAT_LENGTH)
    editBox:SetFontObject("ChatFontNormal")
    editBox:SetAutoFocus(false)
    editBox:HookScript("OnTextChanged", function(self, userInput)
        local text = self:GetText() or ""
        SettingsDrawer:UpdateCharCount(text)
        if userInput then
            ns.Database:Set("presetWhisper", text)
        end
    end)
    editBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    frame.PresetEditBox = editBox

    local placeholderHint = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    placeholderHint:SetPoint("TOPLEFT", presetInputFrame, "BOTTOMLEFT", 0, -6)
    placeholderHint:SetWidth(DRAWER_WIDTH - 36)
    placeholderHint:SetJustifyH("LEFT")
    placeholderHint:SetTextColor(0.68, 0.68, 0.68)
    placeholderHint:SetText("Tokens: {inn}, {zone}, {player}")

    local keybindHeading = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    keybindHeading:SetPoint("TOPLEFT", placeholderHint, "BOTTOMLEFT", -2, -16)
    keybindHeading:SetText("Window Keybind")

    local keybindButton = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    keybindButton:SetSize(DRAWER_WIDTH - 42, 24)
    keybindButton:SetPoint("TOPLEFT", keybindHeading, "BOTTOMLEFT", 0, -6)
    keybindButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    keybindButton:SetScript("OnClick", function(_, buttonName)
        if buttonName == "RightButton" then
            SettingsDrawer:ApplyKeybind(nil)
            return
        end
        if SettingsDrawer.captureState == KeybindCaptureState.CAPTURING then
            SettingsDrawer:SetKeybindCaptureState(KeybindCaptureState.IDLE)
        else
            SettingsDrawer:SetKeybindCaptureState(KeybindCaptureState.CAPTURING)
        end
    end)
    keybindButton:SetScript("OnKeyDown", function(_, key)
        if SettingsDrawer.captureState ~= KeybindCaptureState.CAPTURING then
            return
        end
        if key == "ESCAPE" then
            SettingsDrawer:SetKeybindCaptureState(KeybindCaptureState.IDLE)
            return
        end
        if MODIFIER_KEYS[key] then
            return
        end
        SettingsDrawer:ApplyKeybind(BuildModifiedKeyString(key))
    end)
    keybindButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Window Keybind", 1, 0.82, 0)
        GameTooltip:AddLine("Left-click to bind a key.", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("Right-click to clear the keybind.", 0.9, 0.9, 0.9)
        GameTooltip:Show()
    end)
    keybindButton:SetScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then
            GameTooltip:Hide()
        end
    end)
    frame.KeybindButton = keybindButton

    frame.MagesOnlyCheck = CreateCheckbox(
        content,
        "Mages Only",
        "Limit player searches to Mages. Uncheck to include all classes (Scroll of Liminal Passage works on any resting party member).",
        -196,
        "magesOnly"
    )

    frame.HideOpposingCheck = CreateCheckbox(
        content,
        "Hide Opposing Faction Inns",
        "Hide inns controlled exclusively by the opposing faction while keeping neutral hubs visible.",
        -226,
        "hideOpposingFactionInns",
        function()
            if ns.MainFrame and ns.MainFrame.mapCanvas then
                ns.MainFrame.mapCanvas:RefreshHearthstonePins()
            end
        end
    )

    frame.ExcludeSelfCheck = CreateCheckbox(
        content,
        "Exclude Yourself",
        "Filter your own character out of search results.",
        -256,
        "excludeSelf"
    )

    frame.ShowStatusCheck = CreateCheckbox(
        content,
        "Show Scroll & Rest Status",
        "Display your Scroll of Liminal Passage count and resting indicator in the top bar.",
        -286,
        "showStatusBadges",
        function()
            if ns.MainFrame then
                ns.MainFrame:UpdateStatusBadges()
            end
        end
    )

    frame.ShowMinimapCheck = CreateCheckbox(
        content,
        "Show Minimap Button",
        "Display the Liminal Web hearthstone button on the minimap edge.",
        -316,
        "showMinimapButton",
        function()
            if ns.MinimapButton then
                ns.MinimapButton:RefreshVisibility()
            end
        end
    )

    local hostSharedCheck = CreateCheckbox(
        content,
        "Host on Shared Scrolls Network",
        nil,
        -346,
        "hostOnSharedNetwork",
        function(checked)
            if ns.SharedScrollsProvider then
                ns.SharedScrollsProvider:SetHostingEnabled(checked)
            end
        end
    )
    if hostSharedCheck.SetMotionScriptsWhileDisabled then
        hostSharedCheck:SetMotionScriptsWhileDisabled(true)
    end
    hostSharedCheck:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Host on Shared Scrolls Network", 1, 0.82, 0)
        GameTooltip:AddLine("Opt in to share your resting location and auto-invite Mages via LibSharedScrollsNetwork-3.0.", 0.9, 0.9, 0.9, true)
        if ns.SharedScrollsProvider and ns.SharedScrollsProvider:IsAvailable() then
            local isListed, reason = ns.SharedScrollsProvider:GetListingStatus()
            if isListed then
                GameTooltip:AddLine("Status: Listed and accepting auto-invite requests.", 0.2, 1, 0.35, true)
            else
                local statusLabel = LISTING_REASON_LABELS[reason] or "Not currently listed."
                GameTooltip:AddLine("Status: " .. statusLabel, 0.85, 0.75, 0.45, true)
            end
        else
            GameTooltip:AddLine("Requires optional dependency LibSharedScrollsNetwork-3.0.", 0.9, 0.5, 0.4, true)
        end
        GameTooltip:Show()
    end)
    hostSharedCheck:SetScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then
            GameTooltip:Hide()
        end
    end)
    frame.HostSharedNetworkCheck = hostSharedCheck

    local mapModeHeading = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    mapModeHeading:SetPoint("TOPLEFT", content, "TOPLEFT", 14, -384)
    mapModeHeading:SetText("Default Map View")

    local mapModeLabels = {
        [ns.Database.DefaultMapMode.REMEMBER_LAST] = "Remember Last Map",
        [ns.Database.DefaultMapMode.WORLD] = "World (Azeroth)",
        [ns.Database.DefaultMapMode.CURRENT_CONTINENT] = "Current Continent",
    }

    local mapModeOrder = {
        ns.Database.DefaultMapMode.REMEMBER_LAST,
        ns.Database.DefaultMapMode.WORLD,
        ns.Database.DefaultMapMode.CURRENT_CONTINENT,
    }

    local dropdown = CreateFrame("DropdownButton", nil, content, "WowStyle1DropdownTemplate")
    dropdown:SetWidth(DRAWER_WIDTH - 42)
    dropdown:SetPoint("TOPLEFT", mapModeHeading, "BOTTOMLEFT", 0, -6)
    dropdown:SetupMenu(function(_, rootDescription)
        for _, modeKey in ipairs(mapModeOrder) do
            rootDescription:CreateRadio(
                mapModeLabels[modeKey],
                function()
                    return ns.Database:Get("defaultMapMode") == modeKey
                end,
                function()
                    ns.Database:Set("defaultMapMode", modeKey)
                end
            )
        end
    end)
    frame.DefaultMapDropdown = dropdown

    local resetButton = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    resetButton:SetSize(DRAWER_WIDTH - 42, 24)
    resetButton:SetPoint("TOPLEFT", dropdown, "BOTTOMLEFT", 0, -12)
    resetButton:SetText("Reset Defaults")
    resetButton:SetScript("OnClick", function()
        ns.Database:ResetDefaults()
        SettingsDrawer:RefreshControls()
        if ns.SharedScrollsProvider then
            ns.SharedScrollsProvider:SyncHostingSetting()
        end
        if ns.MinimapButton then
            ns.MinimapButton:RefreshVisibility()
        end
        if ns.MainFrame then
            if ns.MainFrame.mapCanvas then
                ns.MainFrame.mapCanvas:RefreshHearthstonePins()
            end
            ns.MainFrame:UpdateStatusBadges()
        end
    end)

    local sharedLibDivider = content:CreateTexture(nil, "ARTWORK")
    sharedLibDivider:SetColorTexture(0.45, 0.40, 0.30, 0.6)
    sharedLibDivider:SetHeight(1)
    sharedLibDivider:SetPoint("TOPLEFT", content, "TOPLEFT", 14, -476)
    sharedLibDivider:SetPoint("TOPRIGHT", content, "TOPRIGHT", -14, -476)

    local sharedLibStatusText = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sharedLibStatusText:SetPoint("TOPLEFT", content, "TOPLEFT", 14, -486)
    sharedLibStatusText:SetPoint("RIGHT", content, "RIGHT", -14, 0)
    sharedLibStatusText:SetJustifyH("LEFT")
    frame.SharedLibStatusText = sharedLibStatusText

    local sharedLibLinkBox = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
    sharedLibLinkBox:SetSize(DRAWER_WIDTH - 48, 22)
    sharedLibLinkBox:SetPoint("TOPLEFT", sharedLibStatusText, "BOTTOMLEFT", 5, -6)
    sharedLibLinkBox:SetAutoFocus(false)
    sharedLibLinkBox:SetFontObject("GameFontHighlightSmall")
    sharedLibLinkBox:SetText(SHARED_SCROLLS_URL)
    sharedLibLinkBox:SetCursorPosition(0)
    sharedLibLinkBox:SetScript("OnEditFocusGained", function(self)
        self:HighlightText()
    end)
    sharedLibLinkBox:SetScript("OnMouseUp", function(self)
        self:HighlightText()
    end)
    sharedLibLinkBox:SetScript("OnEditFocusLost", function(self)
        self:HighlightText(0, 0)
        self:SetCursorPosition(0)
    end)
    sharedLibLinkBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    sharedLibLinkBox:SetScript("OnTextChanged", function(self, userInput)
        if userInput and self:GetText() ~= SHARED_SCROLLS_URL then
            self:SetText(SHARED_SCROLLS_URL)
            self:HighlightText()
        end
    end)
    sharedLibLinkBox:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("LibSharedScrollsNetwork-3.0", 1, 0.82, 0)
        GameTooltip:AddLine("Click to select, then press Ctrl+C (Cmd+C on Mac) to copy the CurseForge link.", 0.9, 0.9, 0.9, true)
        GameTooltip:AddLine("Install this optional library for cross-addon resting hosts and auto-invites.", 0.75, 0.75, 0.75, true)
        GameTooltip:Show()
    end)
    sharedLibLinkBox:SetScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then
            GameTooltip:Hide()
        end
    end)
    frame.SharedLibLinkBox = sharedLibLinkBox

    local sharedLibCopyHint = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sharedLibCopyHint:SetPoint("TOPLEFT", sharedLibLinkBox, "BOTTOMLEFT", -5, -4)
    sharedLibCopyHint:SetWidth(DRAWER_WIDTH - 42)
    sharedLibCopyHint:SetJustifyH("LEFT")
    sharedLibCopyHint:SetTextColor(0.68, 0.68, 0.68)
    sharedLibCopyHint:SetText("Click link and press Ctrl+C to copy")
    frame.SharedLibCopyHint = sharedLibCopyHint

    frame:SetScript("OnHide", function()
        SettingsDrawer:ClearTransientState()
    end)

    self.frame = frame
    self:RefreshControls()
    return frame
end

function SettingsDrawer:SyncWithWindowState(windowSnapshot)
    if not self.frame then
        return
    end
    local PanelState = ns.WindowStateMachine.PanelState
    if windowSnapshot.windowState == PanelState.OPEN and windowSnapshot.settingsState == PanelState.OPEN then
        self:RefreshControls()
        self.frame:Show()
    else
        self:ClearTransientState()
        self.frame:Hide()
    end
end

function SettingsDrawer:OnInitialize()
    ns.Events:RegisterEvent("UPDATE_BINDINGS", function()
        SettingsDrawer:RefreshKeybindLabel()
    end)
end
