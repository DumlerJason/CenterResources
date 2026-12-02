local ADDON, ns = ...

-- Helpers shared by every API wrapper. Nothing here is specific to one kind of data.
local API = ns.API

-- True for an ordinary (readable) number; false for nil, non-numbers and Midnight "secret" values.
function API.Plain(v)
    return type(v) == "number" and not (issecretvalue and issecretvalue(v))
end

-- Call fn(...) in a pcall; true only if it ran, returned a readable value, and that value is true.
function API.SafeTrue(fn, ...)
    local ok, v = pcall(fn, ...)
    if not ok or (issecretvalue and issecretvalue(v)) then return false end
    return v == true
end

-- Is this a secret value? (diagnostics only)
function API.IsSecret(v)
    return issecretvalue and issecretvalue(v) and true or false
end

-- Number formatting. Accepts secret values (the result goes straight into a FontString).
function API.Abbreviate(v)
    return AbbreviateNumbers(v)
end

API.InCombatLockdown = InCombatLockdown
