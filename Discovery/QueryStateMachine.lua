local _, ns = ...

local QueryStateMachine = ns:RegisterModule("QueryStateMachine")

local QueryState = {
    IDLE = "IDLE",
    QUERYING = "QUERYING",
    READY = "READY",
    THROTTLED = "THROTTLED",
    TIMED_OUT = "TIMED_OUT",
}

QueryStateMachine.QueryState = QueryState

local VALID_TRANSITIONS = {
    [QueryState.IDLE] = {
        [QueryState.QUERYING] = true,
        [QueryState.READY] = true,
        [QueryState.THROTTLED] = true,
    },
    [QueryState.QUERYING] = {
        [QueryState.IDLE] = true,
        [QueryState.READY] = true,
        [QueryState.THROTTLED] = true,
        [QueryState.TIMED_OUT] = true,
        [QueryState.QUERYING] = true,
    },
    [QueryState.READY] = {
        [QueryState.IDLE] = true,
        [QueryState.QUERYING] = true,
        [QueryState.READY] = true,
        [QueryState.THROTTLED] = true,
    },
    [QueryState.THROTTLED] = {
        [QueryState.IDLE] = true,
        [QueryState.QUERYING] = true,
        [QueryState.READY] = true,
        [QueryState.THROTTLED] = true,
    },
    [QueryState.TIMED_OUT] = {
        [QueryState.IDLE] = true,
        [QueryState.QUERYING] = true,
        [QueryState.READY] = true,
        [QueryState.THROTTLED] = true,
    },
}

QueryStateMachine.state = QueryState.IDLE
QueryStateMachine.innData = nil
QueryStateMachine.players = {}
QueryStateMachine.fromCache = false
QueryStateMachine.isCapped = false
QueryStateMachine.cooldownRemaining = 0

local subscribers = {}

function QueryStateMachine:Subscribe(callback)
    subscribers[callback] = true
end

function QueryStateMachine:Unsubscribe(callback)
    subscribers[callback] = nil
end

function QueryStateMachine:Notify()
    local snapshot = {
        state = self.state,
        innData = self.innData,
        players = self.players,
        fromCache = self.fromCache,
        isCapped = self.isCapped,
        cooldownRemaining = self.cooldownRemaining,
    }
    for callback in pairs(subscribers) do
        callback(snapshot)
    end
end

function QueryStateMachine:UpdatePlayers(players)
    if self.state ~= QueryState.READY and self.state ~= QueryState.THROTTLED then
        return false
    end
    self.players = players or {}
    self:Notify()
    return true
end

function QueryStateMachine:Transition(nextState, payload)
    local allowed = VALID_TRANSITIONS[self.state]
    if not allowed or not allowed[nextState] then
        return false
    end

    self.state = nextState
    if payload then
        if payload.innData ~= nil then
            self.innData = payload.innData
        end
        if payload.players ~= nil then
            self.players = payload.players
        end
        if payload.fromCache ~= nil then
            self.fromCache = payload.fromCache
        end
        if payload.isCapped ~= nil then
            self.isCapped = payload.isCapped
        end
        if payload.cooldownRemaining ~= nil then
            self.cooldownRemaining = payload.cooldownRemaining
        end
    end

    if nextState == QueryState.IDLE then
        self.innData = nil
        self.players = {}
        self.fromCache = false
        self.isCapped = false
        self.cooldownRemaining = 0
    end

    self:Notify()
    return true
end

function QueryStateMachine:Reset()
    if self.state == QueryState.IDLE then
        return
    end
    self:Transition(QueryState.IDLE)
end
