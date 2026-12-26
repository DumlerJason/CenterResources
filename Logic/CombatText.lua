local ADDON, ns = ...

-- What a UNIT_COMBAT payload should look like on screen. No widgets here.
-- SECRET VALUES: amount, event, flagText and schoolMask may each be secret. A secret is never compared, calculated with,
-- formatted or used as a table key; a secret amount is only handed back so it can go straight into SetText.

-- Is this value safe to inspect?
local function Readable(v)
    if ns.API.IsSecret(v) then return false end
    if canaccessvalue and not canaccessvalue(v) then return false end
    return true
end

-- Outcomes shown as a word (the client's own localized global string, else the token itself).
local WORDS = { MISS = true, DODGE = true, PARRY = true, BLOCK = true, RESIST = true, ABSORB = true,
                IMMUNE = true, EVADE = true, DEFLECT = true, REFLECT = true }

local function Word(token) return _G[token] or token end

-- Returns text, color {r,g,b}, font size. text may be a SECRET number; nil text = show nothing (then the others are nil).
-- hasText is returned first because a secret text cannot be tested for nil by the caller.
function ns.Logic.CombatText(event, flagText, amount, schoolMask)
    local F = ns.Style.FCT
    local known = Readable(event)          -- false: we cannot tell a hit from a heal from a miss
    if known then
        if WORDS[event] then return true, Word(event), F.colors.miss, F.size end
        if event ~= "WOUND" and event ~= "HEAL" then return false end      -- ENERGIZE and the like
    end

    local flag = Readable(flagText) and flagText or nil
    if Readable(amount) then
        if type(amount) ~= "number" then return false end
        if amount == 0 then                          -- a fully absorbed / blocked hit: say which, never print "0"
            if flag and WORDS[flag] then return true, Word(flag), F.colors.miss, F.size end
            return false
        end
    end

    local size = (flag == "CRITICAL" or flag == "CRUSHING") and F.critSize or F.size
    if known and event == "HEAL" then return true, amount, F.colors.heal, size end
    local color = Readable(schoolMask) and F.schools[schoolMask] or F.colors.damage
    return true, amount, color, size
end
