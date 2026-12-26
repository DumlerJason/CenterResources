local ADDON, ns = ...

-- Console variables. Reading first means a CVar this client does not have is skipped, never an error.
local C = {}
ns.API.CVar = C

-- The value as a string, or nil (no such CVar, no API, or unreadable).
function C.Get(name)
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not get then return nil end
    local ok, v = pcall(get, name)
    if not ok or v == nil or ns.API.IsSecret(v) then return nil end
    return tostring(v)
end

-- true when the client took the value (writes can be refused, for example in combat).
function C.Set(name, value)
    local set = (C_CVar and C_CVar.SetCVar) or SetCVar
    if not set then return false end
    if not pcall(set, name, value) then return false end
    return C.Get(name) == value
end
