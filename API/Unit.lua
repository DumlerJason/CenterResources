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


-- One CheckInteractDistance step as true / false, or nil when it cannot tell (missing API, error, secret result).
local function InteractStep(unit, index)
    if not CheckInteractDistance then return nil end
    local ok, v = pcall(CheckInteractDistance, unit, index)
    if not ok or v == nil or ns.API.IsSecret(v) then return nil end
    return v == true or v == 1
end

-- Distance band of a unit from two CheckInteractDistance steps: "near" (inside the nearer step), "mid" (inside the
-- farther one) or "far"; nil when the client cannot tell. (Steps: 1 inspect ~28yd, 2 trade ~11yd, 3 duel ~10yd, 4 follow
-- ~28yd - /cr rangetest shows what your client says.)
function U.RangeBand(unit, nearStep, midStep)
    local near = InteractStep(unit, nearStep)
    if near == nil then return nil end
    if near then return "near" end
    local mid = InteractStep(unit, midStep)
    if mid == nil then return nil end
    return mid and "mid" or "far"
end

-- Diagnostic for /cr rangetest: what do the range / visibility APIs return for this unit on this client?
-- Every call is protected; a secret result is reported as such (a secret cannot be compared or used for logic).
function U.RangeProbe(unit)
    local out = {}
    local function Show(name, ok, ...)
        local n = select("#", ...)
        if not ok then out[#out + 1] = "  " .. name .. ": ERROR " .. tostring((...)) return end
        local parts = {}
        for i = 1, n do
            local v = select(i, ...)
            parts[#parts + 1] = ns.API.IsSecret(v) and "<secret>" or tostring(v)
        end
        out[#out + 1] = "  " .. name .. ": " .. (n == 0 and "(nothing)" or table.concat(parts, ", "))
    end
    out[#out + 1] = "Range probe for '" .. tostring(unit) .. "' (in combat: " .. tostring(InCombatLockdown and InCombatLockdown()) .. ")"
    Show("UnitExists", pcall(UnitExists, unit))
    Show("UnitCanAttack(player,unit)", pcall(UnitCanAttack, "player", unit))
    if UnitInRange then Show("UnitInRange", pcall(UnitInRange, unit)) end
    if UnitIsVisible then Show("UnitIsVisible", pcall(UnitIsVisible, unit)) end
    if UnitDistanceSquared then Show("UnitDistanceSquared", pcall(UnitDistanceSquared, unit)) end
    if CheckInteractDistance then
        for i = 1, 4 do Show("CheckInteractDistance(" .. i .. ")", pcall(CheckInteractDistance, unit, i)) end
    end
    local itemRange = (C_Item and C_Item.IsItemInRange) or IsItemInRange
    if itemRange then
        -- well-known range-check items (the ones range libraries use): yards -> item id
        for _, e in ipairs({ { 5, 37727 }, { 8, 8149 }, { 10, 32321 }, { 20, 10645 }, { 30, 835 }, { 40, 28767 } }) do
            Show("IsItemInRange " .. e[1] .. "yd", pcall(itemRange, e[2], unit))
        end
    else
        out[#out + 1] = "  IsItemInRange: not available"
    end
    if C_Spell and C_Spell.IsSpellInRange then
        Show("C_Spell.IsSpellInRange(Wrath)", pcall(C_Spell.IsSpellInRange, "Wrath", unit))
    end
    if C_ActionBar and C_ActionBar.IsActionInRange then
        Show("C_ActionBar.IsActionInRange(1 Attack)", pcall(C_ActionBar.IsActionInRange, 1, unit))
    end
    if C_ActionBar and C_ActionBar.IsActionInRange then
        Show("C_ActionBar.IsActionInRange(2 Shoot)", pcall(C_ActionBar.IsActionInRange, 2, unit))
    end
    out[#out + 1] = "  (there is no line-of-sight API; nothing above reports it)"
    return out
end

-- The engine's classification of a unit: "normal", "elite", "rareelite", "rare", "worldboss", "trivial", "minus".
-- nil when the API is missing, errors, or answers with a secret value (a secret cannot be compared).
function U.Classification(unit)
    if not UnitClassification then return nil end
    local ok, v = pcall(UnitClassification, unit)
    if not ok or ns.API.IsSecret(v) or type(v) ~= "string" then return nil end
    return v
end
