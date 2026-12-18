local ADDON, ns = ...

-- Spell casting data for a unit (the cast bars, Frames/CastBar.lua).
-- Another unit's cast is SECRET under the Midnight rules (name, start / end times, interruptible flag...), so nothing
-- here compares or calculates with it: the values are handed back as they are and go straight into widgets
-- (FontString:SetText, StatusBar:SetTimerDuration / SetMinMaxValues).
local API = ns.API
local C = {}
API.Cast = C

-- A value the client gave us: secret counts as present (it IS a cast), only nil / false is "nothing".
-- The secret test comes first so a secret is never compared.
local function Present(v)
    if issecretvalue and issecretvalue(v) then return true end
    return v ~= nil and v ~= false
end

-- What is the unit casting right now?
-- Returns kind ("cast" | "channel" | nil), name, startMS, endMS (all possibly secret).
function C.Info(unit)
    if UnitCastingInfo then
        local ok, name, _, _, s, e = pcall(UnitCastingInfo, unit)
        if ok and Present(name) then return "cast", name, s, e end
    end
    if UnitChannelInfo then
        local ok, name, _, _, s, e = pcall(UnitChannelInfo, unit)
        if ok and Present(name) then return "channel", name, s, e end
    end
    return nil
end

-- The engine's Duration object for the current cast / channel (12.0 API), or nil when the API is missing or fails.
-- A StatusBar animates itself from it (SetTimerDuration), so the secret times never pass through Lua.
function C.Duration(unit, kind)
    local fn = (kind == "channel") and UnitChannelDuration or UnitCastingDuration
    if not fn then return nil end
    local ok, d = pcall(fn, unit)
    if ok and d ~= nil then return d end
    return nil
end

-- Which parts of the API exist on this client (for /cr castbar).
function C.Available()
    return {
        UnitCastingInfo     = UnitCastingInfo ~= nil,
        UnitChannelInfo     = UnitChannelInfo ~= nil,
        UnitCastingDuration = UnitCastingDuration ~= nil,
        UnitChannelDuration = UnitChannelDuration ~= nil,
    }
end
