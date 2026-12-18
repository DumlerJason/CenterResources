local ADDON, ns = ...

-- Power (mana/rage/energy...) and the class's secondary resource (combo points, holy power...).
-- Power values can be SECRET in combat: pass them straight into StatusBar APIs.
local P = {}
ns.API.Power = P

-- Returns powerType, powerToken, current, max.
function P.Read(unit)
    local pType, token = UnitPowerType(unit)
    local cur, max = UnitPower(unit, pType), UnitPowerMax(unit, pType)
    return pType, token, cur, max
end

-- Does this unit have a power bar at all? (A secret max counts as "yes".)
-- The comparison stays INSIDE the protected function: a secret max errors there and counts as "yes".
local function PowerMaxPositive(unit) return UnitPowerMax(unit) > 0 end
function P.HasPower(unit)
    local ok, res = pcall(PowerMaxPositive, unit)
    if ok then return res end
    return true
end

-- Blizzard's colour table for a power: { r, g, b } or nil/false.
function P.BarColor(pType, token)
    return PowerBarColor and ((token and PowerBarColor[token]) or PowerBarColor[pType])
end
function P.BarColorFor(key)
    return PowerBarColor and PowerBarColor[key]
end

-- Secondary resource per class (generic: shows only if the class has one and the client reports a max).
local SECONDARY = {
    ROGUE = "ComboPoints", DRUID = "ComboPoints", PALADIN = "HolyPower",
    WARLOCK = "SoulShards", MONK = "Chi", MAGE = "ArcaneCharges", EVOKER = "Essence",
}

-- Returns the secondary power type and its max, or nil.
function P.FindSecondary()
    local _, class = UnitClass("player")
    local key = class and SECONDARY[class]
    local t = key and Enum and Enum.PowerType and Enum.PowerType[key]
    if not t then return nil end
    local ok, max = pcall(UnitPowerMax, "player", t)
    if not ok then return nil end
    --if issecretvalue and issecretvalue(max) then return nil end
    --if type(max) == "number" and max > 0 then return t, math.min(max, 10) end
    --return nil
    return t, max
end

-- Current value of a power type for the player.
function P.SecondaryCurrent(powerType)
    return UnitPower("player", powerType)
end
