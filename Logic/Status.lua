local ADDON, ns = ...

-- Plain status flags of a unit (PvP, combat, leader, raid marker...), read once.
-- Frames draw them; a nameplate / mob list row can use the same snapshot.
local API, Logic = ns.API, ns.Logic
local U = API.Unit

-- Fills (and returns) `out`, so a frame can reuse one table and create no garbage.
--   exists   : unit exists
--   pvp      : "FFA", or the unit's faction name ("" if unknown), or nil when not flagged
--   inCombat, resting (player only), leader : booleans
--   marker   : raid target index, or false/nil
function Logic.ReadStatus(unit, out)
    out = out or {}
    local exists = U.Exists(unit)
    out.exists = exists

    out.pvp = nil
    if exists and U.IsPVPFreeForAll(unit) then
        out.pvp = "FFA"
    elseif exists and U.IsPVP(unit) then
        out.pvp = U.FactionGroup(unit) or ""
    end

    out.inCombat = exists and U.AffectingCombat(unit) and true or false
    out.resting = unit == "player" and U.IsResting() and true or false
    out.leader = exists and U.IsGroupLeader(unit) and true or false
    out.marker = exists and U.RaidTargetIndex(unit)
    return out
end
