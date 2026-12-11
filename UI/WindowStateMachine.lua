local _, ns = ...

local WindowStateMachine = ns:RegisterModule("WindowStateMachine")

local PanelState = {
    CLOSED = "CLOSED",
    OPEN = "OPEN",
}

local CombatState = {
    OUT_OF_COMBAT = "OUT_OF_COMBAT",
    IN_COMBAT = "IN_COMBAT",
}

WindowStateMachine.PanelState = PanelState
WindowStateMachine.CombatState = CombatState
WindowStateMachine.windowState = PanelState.CLOSED
WindowStateMachine.settingsState = PanelState.CLOSED
WindowStateMachine.playerListState = PanelState.CLOSED
WindowStateMachine.combatState = CombatState.OUT_OF_COMBAT
WindowStateMachine.selectedAnchor = nil
WindowStateMachine.selectedInn = nil

local listeners = {}

function WindowStateMachine:Subscribe(callback)
    listeners[callback] = true
end

function WindowStateMachine:IsInCombat()
    return self.combatState == CombatState.IN_COMBAT or (InCombatLockdown and InCombatLockdown()) or false
end

function WindowStateMachine:Notify()
    local snapshot = {
        windowState = self.windowState,
        settingsState = self.settingsState,
        playerListState = self.playerListState,
        combatState = self.combatState,
        selectedAnchor = self.selectedAnchor,
        selectedInn = self.selectedInn,
    }
    for callback in pairs(listeners) do
        callback(snapshot)
    end
end

function WindowStateMachine:OpenWindow()
    if self.windowState == PanelState.OPEN or self:IsInCombat() then
        return
    end
    self.windowState = PanelState.OPEN
    self:Notify()
end

function WindowStateMachine:CloseWindow()
    if self.windowState == PanelState.CLOSED then
        return
    end
    self.windowState = PanelState.CLOSED
    self.settingsState = PanelState.CLOSED
    self.playerListState = PanelState.CLOSED
    self.selectedAnchor = nil
    self.selectedInn = nil
    if ns.DiscoveryManager then
        ns.DiscoveryManager:CancelActiveQuery()
    end
    self:Notify()
    if ns.PlayerActionMenu then
        ns.PlayerActionMenu:Close()
    end
    if ns.FavoritesPanel then
        ns.FavoritesPanel:FinishDrag(false)
        ns.FavoritesPanel:CloseContextMenu()
    end
end

function WindowStateMachine:ToggleWindow()
    if self.windowState == PanelState.OPEN then
        self:CloseWindow()
    else
        self:OpenWindow()
    end
end

function WindowStateMachine:ToggleSettings()
    if self.windowState ~= PanelState.OPEN then
        return
    end
    if self.settingsState == PanelState.OPEN then
        self.settingsState = PanelState.CLOSED
    else
        self.settingsState = PanelState.OPEN
    end
    self:Notify()
end

function WindowStateMachine:CloseSettings()
    if self.settingsState == PanelState.CLOSED then
        return
    end
    self.settingsState = PanelState.CLOSED
    self:Notify()
end

function WindowStateMachine:OpenPlayerList(anchorFrame, innData)
    if self.windowState ~= PanelState.OPEN then
        return
    end
    self.playerListState = PanelState.OPEN
    self.selectedAnchor = anchorFrame
    self.selectedInn = innData
    self:Notify()
end

function WindowStateMachine:ClosePlayerList()
    if self.playerListState == PanelState.CLOSED then
        return
    end
    self.playerListState = PanelState.CLOSED
    self.selectedAnchor = nil
    self.selectedInn = nil
    if ns.DiscoveryManager then
        ns.DiscoveryManager:CancelActiveQuery()
    end
    self:Notify()
    if ns.PlayerActionMenu then
        ns.PlayerActionMenu:Close()
    end
end

function WindowStateMachine:HandleCombatEntered()
    self.combatState = CombatState.IN_COMBAT
    if self.windowState == PanelState.OPEN then
        self:CloseWindow()
        return
    end
    if ns.PlayerActionMenu then
        ns.PlayerActionMenu:Close()
    end
    if ns.FavoritesPanel then
        ns.FavoritesPanel:FinishDrag(false)
        ns.FavoritesPanel:CloseContextMenu()
    end
    if ns.PartyTeleportButton then
        ns.PartyTeleportButton:ClosePicker()
    end
end

function WindowStateMachine:HandleCombatLeft()
    self.combatState = CombatState.OUT_OF_COMBAT
end

function WindowStateMachine:OnInitialize()
    if (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) then
        self.combatState = CombatState.IN_COMBAT
    else
        self.combatState = CombatState.OUT_OF_COMBAT
    end

    ns.Events:RegisterEvent("PLAYER_REGEN_DISABLED", function()
        WindowStateMachine:HandleCombatEntered()
    end)

    ns.Events:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        WindowStateMachine:HandleCombatLeft()
    end)
end
