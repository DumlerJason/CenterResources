local ADDON, ns = ...

-- Combat / threat glow rules. Decides WHAT the glow should show; Frames/Glow.lua draws it.
local API, Logic = ns.API, ns.Logic
local U, Plain = API.Unit, API.Plain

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

-- Glow rules (player frame), two independent levels:
--   level 1 (Glow1) .. COMBAT: shown while the player is in combat. Always the combat colour (red).
--   level 2 (Glow2) .. THREAT: shown while UnitThreatSituation("player") is 1, 2 or 3, in GetThreatStatusColor(status).
-- Both can show at once. Nothing shows while the frames are unlocked (the preview).
-- Returns combat (0 / 1), threat (0 / 1), and the threat colour r, g, b (nil when there is no threat glow).
function Logic.GlowState(locked)
    local combat, threat, r, g, bl = 0, 0, nil, nil, nil
    if locked then
        local ok, status = pcall(API.Threat.Situation, "player")
        if ok and Plain(status) and status >= 1 and status <= 3 then
            threat = 1
            r, g, bl = Logic.ThreatColor(status)
        end
        if API.SafeTrue(U.AffectingCombat, "player") then combat = 1 end
    end
    return combat, threat, r, g, bl
end
