local ADDON, ns = ...

-- CAST BARS: one under the Target frame, one under the Target nameplate (Frames/UnitPlate.lua builds that one).
-- Both show the TARGET's cast: a bar (gold = cast, filling; green = channel, draining) with the spell name in white.
--
-- Secret values: another unit's cast data is secret in combat, so the bar is driven like the engine's own:
--   1. preferred: the Duration object (UnitCastingDuration / UnitChannelDuration) -> StatusBar:SetTimerDuration;
--      the bar animates itself (channels count down with direction RemainingTime).
--   2. fallback (no Duration API): the start / end times go straight into SetMinMaxValues and an OnUpdate feeds
--      SetValue(GetTime() * 1000); the widget does the comparison. A channel then "drains" by swapping the fill and
--      background colours (the dark fill grows over the green).
--   3. last resort: a full bar with the name (no progress).
-- The spell name goes straight into SetText. Nothing here compares or calculates with a cast value.
--
-- Visibility is by ALPHA (never Show / Hide), because the Target frame's bar is a child of a secure frame and must
-- keep working in combat. Events: UNIT_SPELLCAST_* for "target", PLAYER_TARGET_CHANGED; a light 0.2s watchdog runs
-- only while a bar is showing and hides it if the client stops reporting the cast (a missed stop event).
local API = ns.API
local CAST = ns.Style.CAST
local W = ns.Widgets

local entries = {}      -- { unit, bar, label, enabled = fn, place = fn|nil, active, mode, where }
ns.CastBarEntries = entries

local IMMEDIATE = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate or 0
local DIR = Enum and Enum.StatusBarTimerDirection
local ELAPSED   = DIR and DIR.ElapsedTime   or 0
local REMAINING = DIR and DIR.RemainingTime or 1

------------------------------------------------------------
-- Widget
------------------------------------------------------------
-- `height` = the height of the FILL; the bar is drawn with the Border1 artwork (opaque background, border 9 px / 5 px
-- outside the fill), so the caller anchors the fill and leaves room for the border.
function ns.NewCastBar(parent, height, fontSize)
    local bar = W.MakeBar(parent, 1)
    bar:SetHeight(height)
    W.SetBarTexture(bar, W.BarPath())
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar:EnableMouse(false)
    -- only used by the channel fallback (no Duration API): a colour behind the fill that the dark fill grows over
    bar.drain = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
    bar.drain:SetAllPoints(bar)
    bar.drain:Hide()
    bar.text:ClearAllPoints()
    local font = bar.text:GetFont()
    bar.text:SetFont(font, fontSize, "OUTLINE")
    bar.text:SetTextColor(1, 1, 1)                     -- the spell name is always white
    bar.text:SetPoint("LEFT", bar, "LEFT", 2, 0)
    bar.text:SetPoint("RIGHT", bar, "RIGHT", -2, 0)
    bar.text:SetJustifyH("CENTER")
    if bar.text.SetWordWrap then bar.text:SetWordWrap(false) end
    bar.text:SetDrawLayer("OVERLAY", 3)
    bar:SetAlpha(0)
    return bar
end

-- e = { unit, bar, label, enabled = function() return bool end, place = function() end (optional: re-anchor) }
function ns.RegisterCastBar(e)
    entries[#entries + 1] = e
    return e
end

------------------------------------------------------------
-- Start / stop one bar
------------------------------------------------------------
local function OnUpdateTimes(bar)
    bar:SetValue(GetTime() * 1000)
end

local function Stop(e)
    if not e.active then return end
    e.active, e.mode = false, nil
    e.bar:SetScript("OnUpdate", nil)
    e.bar:SetAlpha(0)
end

local function Start(e, kind, name, s, t)
    local bar = e.bar
    if e.place then ns.Safe(e.place) end

    local col = (kind == "channel") and CAST.channelColor or CAST.castColor
    bar:SetStatusBarColor(col[1], col[2], col[3])
    bar.drain:Hide()
    bar:SetScript("OnUpdate", nil)
    pcall(bar.text.SetText, bar.text, name)            -- a secret name goes straight into SetText

    local mode
    local dur = API.Cast.Duration(e.unit, kind)
    if dur and bar.SetTimerDuration
        and pcall(bar.SetTimerDuration, bar, dur, IMMEDIATE, (kind == "channel") and REMAINING or ELAPSED) then
        mode = "timer"
    elseif s ~= nil and t ~= nil and pcall(bar.SetMinMaxValues, bar, s, t) then
        mode = "times"
        if kind == "channel" then                       -- drain: dark fill grows over the green background
            bar:SetStatusBarColor(0, 0, 0, 0.6)
            bar.drain:SetColorTexture(col[1], col[2], col[3], 1)
            bar.drain:Show()
        end
        OnUpdateTimes(bar)
        bar:SetScript("OnUpdate", OnUpdateTimes)
    else
        mode = "static"
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(1)
    end

    e.active, e.mode, e.kind = true, mode, kind
    bar:SetAlpha(1)
end

------------------------------------------------------------
-- Controller
------------------------------------------------------------
local watch = CreateFrame("Frame")
local watchElapsed = 0

local function AnyActive()
    for _, e in ipairs(entries) do if e.active then return true end end
    return false
end

-- Re-read the unit's cast and start / stop / restart every bar for that unit.
function ns.UpdateCastBars(unit)
    unit = unit or "target"
    local kind, name, s, t = API.Cast.Info(unit)
    for _, e in ipairs(entries) do
        if e.unit == unit then
            local on = kind and e.enabled()
            if on then Start(e, kind, name, s, t) else Stop(e) end
        end
    end
    watch:SetShown(AnyActive())
end

-- Does the unit have buffs? (For the plate bar's position.) The answer is kept until the unit's auras change or the
-- target changes, so the game's aura data (a new table per query) is only fetched when it can have changed.
-- Values: true / false, or "?" when the client could not tell (the caller treats that as "has buffs").
local buffCache = {}
function ns.CastUnitHasBuffs(unit)
    local v = buffCache[unit]
    if v == nil then
        v = API.Aura.HasAny(unit, "HELPFUL")
        if v == nil then v = "?" end
        buffCache[unit] = v
    end
    if v == "?" then return nil end
    return v
end

-- Re-anchor the showing bars (the plate's bar follows whether the target has buffs).
local function PlaceActive(unit)
    for _, e in ipairs(entries) do
        if e.unit == unit and e.active and e.place then ns.Safe(e.place) end
    end
end

-- Watchdog: only runs while a bar is showing. Hides a bar whose cast the client no longer reports.
local checked = {}      -- the watchdog's scratch table: emptied every pass, never handed out
watch:Hide()
watch:SetScript("OnUpdate", function(self, elapsed)
    watchElapsed = watchElapsed + elapsed
    if watchElapsed < 0.2 then return end
    watchElapsed = 0
    local units = wipe(checked)
    for _, e in ipairs(entries) do
        if e.active and not units[e.unit] then
            units[e.unit] = true
            if not API.Cast.Info(e.unit) then ns.Safe(ns.UpdateCastBars, e.unit) end
        end
    end
    if not AnyActive() then self:Hide() end
end)

local CAST_EVENTS = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE",
    "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_UPDATE",
    "UNIT_SPELLCAST_EMPOWER_STOP",
}

local ev = CreateFrame("Frame")
for _, e in ipairs(CAST_EVENTS) do pcall(ev.RegisterUnitEvent, ev, e, "target") end
pcall(ev.RegisterUnitEvent, ev, "UNIT_AURA", "target")
pcall(ev.RegisterEvent, ev, "PLAYER_TARGET_CHANGED")
function ns.OnCastBarEvent(event, unit)
    if not ns.DB then return end                         -- before ADDON_LOADED: no settings yet
    if event == "UNIT_AURA" then
        buffCache[unit or "target"] = nil
        PlaceActive(unit)
    else
        if event == "PLAYER_TARGET_CHANGED" then buffCache.target = nil end
        ns.UpdateCastBars("target")
    end
end
ev:SetScript("OnEvent", function(_, event, unit) ns.Safe(ns.OnCastBarEvent, event, unit) end)

------------------------------------------------------------
-- The Target FRAME's bar (called from ns.LayoutBlock, out of combat)
------------------------------------------------------------
-- Under the health bar (below the name when the name is shown); its fill is exactly as long as the health bar's fill.
function ns.LayoutFrameCastBar(b)
    if b.unit ~= "target" then return end
    if not b.castbar then
        local bar = ns.NewCastBar(b.root, CAST.frameH, CAST.frameFont)
        W.SetBarLevel(bar, b.root:GetFrameLevel() + 1)
        b.castbar = bar
        b.castEntry = ns.RegisterCastBar({
            unit = "target", bar = bar, label = "Target frame",
            enabled = function() local c = ns.Cfg("target") return c.enabled and c.castbar end,
        })
        b.castEntry.where = "under the target frame"
    end
    local c = ns.Cfg("target")
    -- fill to fill: the health bar's bottom border + the gap + the cast bar's top border (+ the name when it is shown)
    local dy = ns.Style.BAR.padY + CAST.frameGap + ns.Style.BAR.padY + (c.showName and CAST.frameNameH or 0)
    local bar = b.castbar
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", b.health, "BOTTOMLEFT", 0, -dy)
    bar:SetPoint("TOPRIGHT", b.health, "BOTTOMRIGHT", 0, -dy)
    bar:SetHeight(CAST.frameH)
    ns.UpdateCastBars("target")
end

------------------------------------------------------------
-- /cr castbar
------------------------------------------------------------
function ns.DescribeCastBars()
    local out = {}
    local function S(v) if API.IsSecret(v) then return "<secret>" end return tostring(v) end
    local a = API.Cast.Available()
    out[#out + 1] = "Cast bars: APIs - UnitCastingInfo " .. tostring(a.UnitCastingInfo) .. ", UnitChannelInfo "
        .. tostring(a.UnitChannelInfo) .. ", UnitCastingDuration " .. tostring(a.UnitCastingDuration)
        .. ", UnitChannelDuration " .. tostring(a.UnitChannelDuration)
    local kind, name, s, t = API.Cast.Info("target")
    out[#out + 1] = "  target casting: " .. tostring(kind) .. (kind and (" | name " .. S(name) .. " | start " .. S(s)
        .. " | end " .. S(t) .. " | duration object " .. tostring(API.Cast.Duration("target", kind) ~= nil)) or "")
    out[#out + 1] = "  target has buffs (for the plate bar): " .. tostring(ns.CastUnitHasBuffs("target"))
        .. " (nil = cannot tell, treated as yes)"
    if #entries == 0 then out[#out + 1] = "  no cast bars built yet" end
    for _, e in ipairs(entries) do
        out[#out + 1] = "  " .. e.label .. ": " .. (e.enabled() and "ON" or "OFF") .. " | showing " .. tostring(e.active)
            .. (e.active and (" (" .. tostring(e.kind) .. ", mode " .. tostring(e.mode) .. ")") or "")
            .. " | placed " .. tostring(e.where or "-")
    end
    return out
end
