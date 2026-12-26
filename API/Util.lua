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

-- This addon's version, from the .toc ("## Version"). nil if the client cannot tell.
function API.AddonVersion()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if not get then return nil end
    local ok, v = pcall(get, ADDON, "Version")
    if ok and type(v) == "string" and v ~= "" then return v end
    return nil
end

-- Does the client have this texture atlas? (C_Texture.GetAtlasInfo). false when the API is missing or errors.
-- (Not cached here: the elite pips cache their decision per kind, Widgets.lua.)
function API.AtlasExists(name)
    if not name or not (C_Texture and C_Texture.GetAtlasInfo) then return false end
    local ok, info = pcall(C_Texture.GetAtlasInfo, name)
    return ok and info ~= nil and info ~= false
end

-- FileDataID of a texture path (GetFileIDFromPath), or nil. For a file inside an addon folder a nil answer is NOT proof
-- that the file is missing (the client may only know its own files): use the preview (/cr textures) to see for sure.
function API.FileID(path)
    if not GetFileIDFromPath then return nil end
    local ok, id = pcall(GetFileIDFromPath, path)
    if ok and type(id) == "number" then return id end
    return nil
end

-- This addon's memory use in KB (Blizzard's counter, which includes garbage not yet collected), or nil.
local function ReadAddonMemory()
    UpdateAddOnMemoryUsage()
    return GetAddOnMemoryUsage(ADDON)
end
function API.AddonMemoryKB()
    if not (UpdateAddOnMemoryUsage and GetAddOnMemoryUsage) then return nil end
    local ok, kb = pcall(ReadAddonMemory)
    if ok and type(kb) == "number" then return kb end
    return nil
end
