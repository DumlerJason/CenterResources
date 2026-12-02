local ADDON, ns = ...

-- Combat / threat glow rules. Decides WHAT the glow should show; Frames/Glow.lua draws it.
local API, Logic = ns.API, ns.Logic
local U, Plain = API.Unit, API.Plain
local GLOW = ns.Style.GLOW

-- Threat colour for status 1..3 (GetThreatStatusColor, with the stock colours as a fallback)
local THREAT_FALLBACK = { [1] = { 1, 1, 0.47 }, [2] = { 1, 0.6, 0 }, [3] = { 1, 0, 0 } }
function Logic.ThreatColor(status)
    if API.Threat.HasStatusColor() then
        local ok, r, g, bl = pcall(API.Threat.StatusColor, status)
        if ok and Plain(r) and Plain(g) and Plain(bl) then return r, g, bl end
    end
    local c = THREAT_FALLBACK[status]
    return c[1], c[2], c[3]
end

-- Glow rules (player frame):
--   UnitThreatSituation("player") = 1/2/3 ............... GetThreatStatusColor(status)
--   status 0 or nil (or unreadable) AND still in combat .. combat red
--   anything else (0/nil and out of combat) .............. no glow
-- Returns alpha (0 or 1) and r, g, b; r, g, b are nil when there is no glow.
function Logic.GlowState(locked)
    local ta, r, g, bl = 0, nil, nil, nil
    if locked then
        local ok, status = pcall(API.Threat.Situation, "player")
        if ok and Plain(status) and status >= 1 and status <= 3 then
            ta = 1
            r, g, bl = Logic.ThreatColor(status)
        elseif API.SafeTrue(U.AffectingCombat, "player") then
            ta, r, g, bl = 1, GLOW.color[1], GLOW.color[2], GLOW.color[3]
        end
    end
    return ta, r, g, bl
end
