local ADDON, ns = ...

-- Which column each available nameplate goes in, and how its level is shown.
--   column 1 : mobs and enemies   = NPCs the player can attack (and anything we cannot tell)
--   column 2 : players            = any player, friendly or unfriendly
--   column 3 : others             = friendly / non-attackable NPCs, pets, minions
-- Unit data may be SECRET in combat, so nothing here sorts or merges by name or level, and an
-- unreadable answer never drops a plate: an unreadable "is player" means "not a player", an
-- unreadable "can attack" means "attackable" (so the plate lands in column 1).
local API, Logic = ns.API, ns.Logic
local NP, U = API.NamePlate, API.Unit

Logic.PLATE_COLUMNS = { "mobs", "players", "others" }

-- 1, 2 or 3 (see above).
function Logic.ClassifyPlate(token)
    if API.SafeTrue(U.IsPlayer, token) then return 2 end
    local ok, v = pcall(U.CanAttack, "player", token)
    if ok and not API.IsSecret(v) and v == false then return 3 end
    return 1
end

-- Returns columns, totals
--   columns[c] : up to `limit` unit tokens ("nameplate3") for column c, in the order the client lists them
--   totals[c]  : how many plates belong in column c in all (may be more than #columns[c])
function Logic.CollectPlates(limit)
    local columns, totals = { {}, {}, {} }, { 0, 0, 0 }
    for _, plate in ipairs(NP.All()) do
        if not NP.IsForbidden(plate) then
            local token = NP.UnitToken(plate)
            if token then
                local c = Logic.ClassifyPlate(token)
                totals[c] = totals[c] + 1
                if totals[c] <= limit then columns[c][totals[c]] = token end
            end
        end
    end
    return columns, totals
end

-- What to write as the level: a number, "??" (level unknown, e.g. a boss skull) or, if the client
-- hides the level, the secret value itself (it can only be passed straight into SetText).
function Logic.PlateLevel(token)
    local ok, lvl = pcall(U.Level, token)
    if not ok then return "??" end
    if API.IsSecret(lvl) then return lvl end
    if API.Plain(lvl) and lvl > 0 then return lvl end
    return "??"
end
