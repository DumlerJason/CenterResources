local ADDON, ns = ...

-- Threat. UnitThreatSituation is not guaranteed on every client: callers pcall these.
local T = {}
ns.API.Threat = T

-- 0..3 or nil (nil = not on any threat list).
function T.Situation(unit) return UnitThreatSituation(unit) end

function T.HasStatusColor() return GetThreatStatusColor ~= nil end
function T.StatusColor(status) return GetThreatStatusColor(status) end
