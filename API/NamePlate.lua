local ADDON, ns = ...

-- Nameplates. The engine owns the plate frames (one per visible unit, positioned in the world);
-- addons may anchor their own frames to a plate and restyle it, but must not move it.
-- Every raw C_NamePlate call is here. All of these are safe to call in and out of combat.
-- Plates for some units are FORBIDDEN (protected): never touch a forbidden plate.
--
-- Plate events (NAME_PLATE_UNIT_ADDED / REMOVED ...) are registered by Frames/NamePanel.lua.
-- Not implemented yet: hiding or restyling Blizzard's own plate visuals.
local N = {}
ns.API.NamePlate = N

-- The plate frame for a unit token ("target", "nameplate3"...), or nil.
function N.ForUnit(unit)
    return C_NamePlate and C_NamePlate.GetNamePlateForUnit(unit) or nil
end

-- All currently visible (non-forbidden) plates, in no particular order.
function N.All()
    return C_NamePlate and C_NamePlate.GetNamePlates() or {}
end

function N.IsForbidden(plate)
    return plate.IsForbidden and plate:IsForbidden() or false
end

-- Is this unit's plate behind the camera (not drawn)? false when the client cannot tell.
function N.IsBehindCamera(token)
    local m = C_NamePlateManager
    if not (m and m.IsNamePlateUnitBehindCamera and token) then return false end
    local ok, v = pcall(m.IsNamePlateUnitBehindCamera, token)
    return ok and not ns.API.IsSecret(v) and v == true
end

-- Can we anchor to this plate right now? (not forbidden, shown, has a screen position, not behind the camera)
-- Returns ok, reason ("forbidden" / "not shown" / "behind camera"). A plate without a screen position is NOT
-- rejected: a frame anchored to it simply is not drawn until the plate has one.
function N.IsDrawn(plate)
    if not plate then return false, "no plate" end
    if N.IsForbidden(plate) then return false, "forbidden" end
    local ok, shown = pcall(plate.IsShown, plate)
    if not ok then return false, "IsShown failed" end
    if not shown then return false, "not shown" end
    if N.IsBehindCamera(N.UnitToken(plate)) then return false, "behind camera" end
    return true, "ok"
end

-- The unit token a plate currently shows ("nameplate3"), or nil.
function N.UnitToken(plate)
    return plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit) or nil
end
