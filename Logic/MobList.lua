local ADDON, ns = ...

-- Which mobs go on the list above the target's nameplate.
-- Nothing here compares or calculates with unit data that may be secret: the target is excluded by
-- comparing plate FRAMES (always safe), and the enemy test only ever excludes a unit when the
-- client clearly says "not attackable".
local API, Logic = ns.API, ns.Logic
local NP, U = API.NamePlate, API.Unit

-- Is this plate's unit an enemy? Unreadable answers count as "yes" so no mob is silently dropped.
local function IsEnemy(token)
    local ok, v = pcall(U.CanAttack, "player", token)
    if ok and not API.IsSecret(v) and v == false then return false end
    return true
end

-- Returns tokens, targetPlate, total
--   tokens      : unit tokens ("nameplate3") of up to `limit` enemy plates, excluding the target's
--   targetPlate : the target's plate frame, or nil (no target, target has no plate, plate forbidden)
--   total       : how many enemy plates there are in all (may be more than #tokens)
function Logic.CollectMobs(limit)
    local targetPlate = NP.ForUnit("target")
    if not targetPlate or NP.IsForbidden(targetPlate) then return {}, nil, 0 end
    local tokens, total = {}, 0
    for _, plate in ipairs(NP.All()) do
        if plate ~= targetPlate and not NP.IsForbidden(plate) then
            local token = NP.UnitToken(plate)
            if token and IsEnemy(token) then
                total = total + 1
                if total <= limit then tokens[total] = token end
            end
        end
    end
    return tokens, targetPlate, total
end
