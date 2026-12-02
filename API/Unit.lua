local ADDON, ns = ...

-- Unit identity / state. Every raw Unit* call used by the addon is listed here once.
-- Plain aliases are the client functions themselves (same arguments, same return values, same
-- secret-value behaviour). Anything that can be missing on a client is a lazy wrapper instead.
local U = {}
ns.API.Unit = U

U.Exists           = UnitExists
U.Name             = UnitName
U.Level            = UnitLevel
U.GUID             = UnitGUID
U.IsPlayer         = UnitIsPlayer

-- Tapped by somebody else (the engine greys such a unit's nameplate bar). Never errors, false when unknown / secret.
function U.IsTapDenied(unit)
    if not UnitIsTapDenied then return false end
    local ok, v = pcall(UnitIsTapDenied, unit)
    if not ok or ns.API.IsSecret(v) then return false end
    return v == true
end
U.Class            = UnitClass
U.Reaction         = UnitReaction
U.FactionGroup     = UnitFactionGroup
U.IsFriend         = UnitIsFriend
U.CanAttack        = UnitCanAttack
U.IsUnit           = UnitIsUnit
U.PlayerControlled = UnitPlayerControlled
U.IsDeadOrGhost    = UnitIsDeadOrGhost
U.IsPVP            = UnitIsPVP
U.IsPVPFreeForAll  = UnitIsPVPFreeForAll
U.IsGroupLeader    = UnitIsGroupLeader
U.AffectingCombat  = UnitAffectingCombat
U.RaidTargetIndex  = GetRaidTargetIndex
U.IsResting        = IsResting

-- Texture setters that take a unit.
U.SetPortrait      = SetPortraitTexture
U.SetRaidMarker    = SetRaidTargetIconTexture

-- The engine's own selection colour (red/yellow/green/orange...). Not present on every client.
function U.HasSelectionColor() return UnitSelectionColor ~= nil end
function U.SelectionColor(unit) return UnitSelectionColor(unit) end

-- Blizzard colour tables: the colour table ({ r, g, b }) for a class token / reaction, or nil.
function U.ClassColor(class)
    return class and RAID_CLASS_COLORS[class]
end
function U.ReactionColor(reaction)
    return reaction and FACTION_BAR_COLORS and FACTION_BAR_COLORS[reaction]
end
