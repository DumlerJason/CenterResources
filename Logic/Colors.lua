local ADDON, ns = ...

-- Colour decisions made from unit data. No widgets here: these return numbers (r, g, b).
-- A nameplate / mob list row asks the same questions, so it calls these too.
local API, Logic = ns.API, ns.Logic
local U, Plain = API.Unit, API.Plain

local WHITE = { 1.00, 1.00, 1.00 }

-- Units whose health bar and level follow the engine's selection colour / difficulty rules
-- (everything else is always green / white). Nameplate tokens ("nameplate1".."nameplate40") count too.
Logic.SELECTION_UNITS = { target = true, targettarget = true, focus = true }
function Logic.UsesSelectionColor(unit)
    return Logic.SELECTION_UNITS[unit] or (type(unit) == "string" and unit:find("^nameplate") ~= nil) or false
end

-- Portrait ring colour: class colour for players, reaction colour otherwise.
function Logic.RingColor(unit)
    if U.Exists(unit) then
        if U.IsPlayer(unit) then
            local _, class = U.Class(unit)
            local c = U.ClassColor(class)
            if c then return c.r, c.g, c.b end
        end
        local reaction = U.Reaction(unit, "player")
        local c = U.ReactionColor(reaction)
        if c then return c.r, c.g, c.b end
    end
    return 0.2, 0.8, 0.2
end

-- Is this unit a pet / minion controlled by a player of the SAME faction as the player (own pet included)?
-- All comparisons happen inside the pcall, so a secret value just makes this return false.
-- (The checks live in a function made once and are called through pcall(fn, unit): no new function per call.)
local function FriendlyPlayerPetCheck(unit)
    if not U.Exists(unit) or U.IsPlayer(unit) then return false end
    if U.IsUnit(unit, "pet") then return true end
    if not U.PlayerControlled(unit) then return false end
    local mine, theirs = U.FactionGroup("player"), U.FactionGroup(unit)
    if mine and theirs then return mine == theirs end
    return U.IsFriend("player", unit) and true or false
end

local function IsFriendlyPlayerPet(unit)
    local ok, res = pcall(FriendlyPlayerPetCheck, unit)
    return ok and res == true
end

-- Same faction as the player? The comparison stays INSIDE the pcall (a secret faction cannot be compared).
local function SameFactionCheck(unit)
    return U.FactionGroup(unit) == U.FactionGroup("player")
end

-- Health bar colour (r, g, b).
--   target / targettarget / focus : same-faction players and pets green, otherwise the engine's selection colour
--   everyone else (player, pet)   : green
-- Health bar colour for the NAMEPLATES: grey while the unit is tapped by someone else (like the engine's plates),
-- otherwise the same scheme as the target frame.
local TAPPED = { 0.5, 0.5, 0.5 }
function Logic.PlateHealthColor(unit)
    if U.Exists(unit) and U.IsTapDenied(unit) then return TAPPED[1], TAPPED[2], TAPPED[3] end
    return Logic.HealthColor(unit)
end

function Logic.HealthColor(unit)
    if Logic.UsesSelectionColor(unit) then
        -- Health bar follows the engine's selection colour (red/yellow/green/orange...).
        local r, gg, bb
        -- Same-faction players use the same green as the player's own bar.
        if U.Exists(unit) and U.IsPlayer(unit) then
            local ok, same = pcall(SameFactionCheck, unit)
            if ok and same == true then r, gg, bb = 0.2, 0.8, 0.2 end
        end
        -- Pets of same-faction players are green as well.
        if not r and IsFriendlyPlayerPet(unit) then r, gg, bb = 0.2, 0.8, 0.2 end
        if not r and U.Exists(unit) and U.HasSelectionColor() then
            local ok, cr, cg, cb = pcall(U.SelectionColor, unit)
            if ok and Plain(cr) and Plain(cg) and Plain(cb) then r, gg, bb = cr, cg, cb end
        end
        if r then return r, gg, bb end
        return 0.2, 0.8, 0.2
    end
    -- player and pet: always green
    return 0.2, 0.8, 0.2
end

-- ---------------------------------------------------------------------------------------------
-- Level number colours (names are always white)
--   TARGET, TARGET OF TARGET and FOCUS share the same rules; player and pet levels are white.
--     attackable unit (mob or unfriendly player) ... a calculated colour (see DIFF table below)
--     friendly NPC / friendly player ................ white
--     unattackable, non-friendly NPC ................ UnitSelectionColor (the engine's orange)
-- ---------------------------------------------------------------------------------------------
-- Calculated mob difficulty colours (GetCreatureDifficultyColor / GetQuestDifficultyColor disagree
-- with the client's nameplates, so the thresholds are our own). diff = mob level - player level.
-- Tune these against the nameplates: every diff >= DIFF.red is red, ... every diff <= DIFF.grey is grey.
local DIFF = {
    red    =  5,   -- diff >=  5
    orange =  3,   -- diff 3..4
    yellow = -2,   -- diff -2..2
    grey   = -7,   -- diff <= -7 grey; between yellow and grey is green
}
local DIFF_COLORS = {
    red    = { 1.00, 0.10, 0.10 },
    orange = { 1.00, 0.50, 0.25 },
    yellow = { 1.00, 1.00, 0.00 },
    green  = { 0.25, 0.75, 0.25 },
    grey   = { 0.50, 0.50, 0.50 },
}

local function DifficultyColor(unit)
    local lvl, mine = U.Level(unit), U.Level("player")
    if not (Plain(lvl) and Plain(mine)) then return WHITE end
    if lvl <= 0 then return DIFF_COLORS.red end   -- "??" (skull)
    local d = lvl - mine
    if d >= DIFF.red then return DIFF_COLORS.red end
    if d >= DIFF.orange then return DIFF_COLORS.orange end
    if d >= DIFF.yellow then return DIFF_COLORS.yellow end
    if d > DIFF.grey then return DIFF_COLORS.green end
    return DIFF_COLORS.grey
end

local SEL_COLOR = { 1, 1, 1 }   -- scratch colour for PickLevelColor (never kept by anyone: only its numbers are used)
local function PickLevelColor(unit)
    if U.CanAttack("player", unit) then return DifficultyColor(unit) end
    if U.IsPlayer(unit) or U.IsFriend("player", unit) then return WHITE end
    -- unattackable, non-friendly NPC: use the selection colour
    if U.HasSelectionColor() then
        local r, g, b = U.SelectionColor(unit)
        if Plain(r) and Plain(g) and Plain(b) then
            SEL_COLOR[1], SEL_COLOR[2], SEL_COLOR[3] = r, g, b     -- reused: SafeColor reads it straight away
            return SEL_COLOR
        end
    end
    return WHITE
end

local function SafeColor(fn, unit)
    local ok, c = pcall(fn, unit)   -- any restricted value -> plain white
    c = (ok and c) or WHITE
    return c[1], c[2], c[3]
end

-- Level number colour (r, g, b): see the rules above.
function Logic.LevelColor(unit)
    if Logic.UsesSelectionColor(unit) then
        return SafeColor(PickLevelColor, unit)
    end
    return 1, 1, 1
end
