local _, ns = ...

local SecretGuards = ns:RegisterModule("SecretGuards")

function SecretGuards:IsSecret(value)
    if issecretvalue and issecretvalue(value) then
        return true
    end
    if type(value) == "table" and issecrettable and issecrettable(value) then
        return true
    end
    return false
end

function SecretGuards:CanRead(value)
    if value == nil then
        return false
    end
    if type(value) == "table" then
        if canaccesstable then
            return canaccesstable(value)
        end
        return not self:IsSecret(value)
    end
    if canaccessvalue then
        return canaccessvalue(value)
    end
    return not self:IsSecret(value)
end

function SecretGuards:SafeString(value)
    if not self:CanRead(value) then
        return nil
    end
    if type(value) ~= "string" then
        return nil
    end
    return value
end

function SecretGuards:Scrub(...)
    if scrubsecretvalues then
        return scrubsecretvalues(...)
    end
    return ...
end
