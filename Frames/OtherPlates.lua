local ADDON, ns = ...

-- MINIMAL NAMEPLATES for every nameplate unit except the one the custom Target plate is showing:
--
--   Goblin Tinker                (12)        name: white, left, same font as the big plates
--   ===================                       thin health bar underneath (ends before the pip); the target frame's colour
--                                             scheme, GREY while the unit is tapped by someone else
-- Alignment: the pip's TOP is level with the top of the letters, the health bar's BOTTOM edge is level with the pip's
-- bottom edge (Style.MINI.textTop / barH).
--
-- The level is a small pip on the right (the same pip size and level font as the big plates' pip). No portrait, power
-- bar or auras. The engine's own plate is hidden (alpha 0 on its UnitFrame, restored when ours is not showing),
-- and our frame is anchored to the engine plate and follows it, like the big plates (Frames/UnitPlate.lua).
-- Settings in ns.Cfg("otherplates"): enabled, hideDefault, scale, pos (px offset from the engine plate's centre).
--
-- COST: there can be ~40 plates, so nothing here runs per plate at 10 Hz. Health bars update from UNIT_HEALTH /
-- UNIT_MAXHEALTH; plates appear / disappear with NAME_PLATE_UNIT_ADDED / REMOVED; and a sweep once a second
-- (OtherPlatesTick, called by the 0.1s ticker every 10th time) refreshes names, levels, colours and reconciles the
-- list (a plate whose event we missed, a plate that went behind the camera...).
local API, Logic = ns.API, ns.Logic
local U, NP = API.Unit, API.NamePlate
local T, M, PIP = ns.Style.PLATE, ns.Style.MINI, ns.Style.PIP
local W = ns.Widgets

local byPlate = {}      -- engine plate frame -> our frame set (a pool: engine plates are reused for other units)
local byToken = {}      -- "nameplate3" -> frame set, while that plate is active
local state = { ticks = 0 }

------------------------------------------------------------
-- One minimal plate
------------------------------------------------------------
local function Make()
    local m = {}
    local PB = T.pipSize
    local PC = PB * PIP.size / (PIP.size - 2 * PIP.fitInset)      -- level pip artwork canvas, as in Layout.lua

    m.root = CreateFrame("Frame", nil, UIParent)
    m.root:SetFrameStrata("LOW")
    -- vertical layout: the pip's top is level with the top of the letters, the health bar's bottom with the pip's bottom
    --   y = 0 .. textTop           empty space above the letters
    --   y = textTop .. textTop+PB  the level pip (and the letters + the bar beside / under them)
    local rootH = M.textTop + PB
    m.root:SetSize(M.width, rootH)
    m.root:EnableMouse(false)
    m.root:Hide()
    local lvl = m.root:GetFrameLevel()

    m.name = W.MakeText(m.root, T.nameFont)
    m.name:SetPoint("TOPLEFT", m.root, "TOPLEFT", 0, 0)
    m.name:SetWidth(M.width - PB - M.pipGap)
    m.name:SetHeight(M.nameH)
    m.name:SetJustifyH("LEFT")
    if m.name.SetWordWrap then m.name:SetWordWrap(false) end

    m.bar = W.MakeBar(m.root)
    m.bar:SetFrameLevel(lvl + 1)
    m.bar:SetSize(M.width - PB - M.pipGap, M.barH)         -- as wide as the name: it must not run under the pip
    m.bar:SetPoint("TOPLEFT", m.root, "TOPLEFT", 0, -(rootH - M.barH))      -- bottom edge = the pip's bottom edge
    m.bar.text:Hide()

    local icons = CreateFrame("Frame", nil, m.root)
    icons:SetAllPoints(m.root)
    icons:SetFrameLevel(lvl + 3)
    m.pip = W.MakeBadgeBG(icons)
    for _, t in ipairs({ m.pip, m.pip.border }) do
        t:ClearAllPoints()
        t:SetPoint("CENTER", m.root, "TOPRIGHT", -PB / 2, -(M.textTop + PB / 2))
        t:SetSize(PC, PC)
    end
    m.level = W.MakeText(icons, T.levelFont)
    m.level:SetDrawLayer("OVERLAY", 3)
    m.level:SetPoint("CENTER", m.root, "TOPRIGHT", -PB / 2, -(M.textTop + PB / 2))
    return m
end

local function UpdateHealth(m)
    local cur, max = API.Health.Read(m.token)
    W.SetBarValue(m.bar, cur, max)
end

-- name, level, colours (the target frame's scheme: Logic.HealthColor / LevelColor work for nameplate tokens)
local function UpdateLook(m)
    local unit = m.token
    pcall(m.name.SetText, m.name, API.Unit.Name(unit))          -- the name may be a secret value
    m.name:SetTextColor(1, 1, 1)
    m.bar:SetStatusBarColor(Logic.PlateHealthColor(unit))
    W.ShowBadge(m.pip, true)
    m.level:Show()
    pcall(m.level.SetText, m.level, Logic.PlateLevel(unit))     -- a secret level goes straight into SetText
    m.level:SetTextColor(Logic.LevelColor(unit))
end

local function ReleaseEngine(m)
    if m.held then ns.ReleaseEnginePlate(m.held); m.held = nil end
end

local function HidePlate(m)
    if m.shown then m.root:Hide(); m.shown = false end
    ReleaseEngine(m)
    m.anchored = nil
end

-- Decide whether this plate shows, and bring it up to date. force = re-anchor.
local function Evaluate(m, force)
    if not (m.plate and m.token) then HidePlate(m) return end
    local c = ns.Cfg("otherplates")

    local want = c.enabled and NP.IsDrawn(m.plate) and U.Exists(m.token)
    -- the target's plate belongs to the custom Target plate while that is enabled
    if want and ns.Cfg("targetplate").enabled and m.plate == ns.EngineTargetPlate() then want = false end
    if not want then HidePlate(m) return end

    if force or m.anchored ~= m.plate or m.scale ~= c.scale or m.x ~= c.pos.x or m.y ~= c.pos.y then
        m.root:SetScale(c.scale)
        m.root:ClearAllPoints()
        m.root:SetPoint("CENTER", m.plate, "CENTER", c.pos.x / c.scale, c.pos.y / c.scale)
        m.anchored, m.scale, m.x, m.y = m.plate, c.scale, c.pos.x, c.pos.y
    end

    if c.hideDefault then
        if not m.held then m.held = ns.HoldEnginePlate(m.plate) end
    else
        ReleaseEngine(m)
    end

    local path = W.BarPath()
    if path ~= m.path then m.bar:SetStatusBarTexture(path); m.path = path end

    local fresh = not m.shown
    if fresh then m.root:Show(); m.shown = true end
    if fresh or force then UpdateLook(m) end
    UpdateHealth(m)
end

------------------------------------------------------------
-- Plates coming and going
------------------------------------------------------------
local function Deactivate(m)
    if m.token and byToken[m.token] == m then byToken[m.token] = nil end
    HidePlate(m)
    m.token, m.plate = nil, nil
end

local function Activate(token, plate)
    if not plate or NP.IsForbidden(plate) then return end
    local m = byPlate[plate]
    if not m then m = Make(); byPlate[plate] = m end
    if m.token and m.token ~= token and byToken[m.token] == m then byToken[m.token] = nil end
    local other = byToken[token]
    if other and other ~= m then Deactivate(other) end       -- the token moved to a different plate frame
    m.token, m.plate = token, plate
    byToken[token] = m
    Evaluate(m)
end

function ns.EvaluateOtherPlates(force)
    for _, m in pairs(byToken) do Evaluate(m, force) end
end

-- Once a second: pick up plates whose event we missed, drop plates that are gone, refresh names / levels / colours.
local function Sweep()
    local live = {}
    for _, plate in ipairs(NP.All()) do
        local token = NP.UnitToken(plate)
        if token then
            live[token] = plate
            local m = byToken[token]
            if not (m and m.plate == plate) then Activate(token, plate) end
        end
    end
    for token, m in pairs(byToken) do
        if live[token] ~= m.plate then Deactivate(m) end
    end
    for _, m in pairs(byToken) do
        Evaluate(m)
        if m.shown then UpdateLook(m); UpdateHealth(m) end
    end
end

function ns.OtherPlatesTick()
    state.ticks = state.ticks + 1
    if state.ticks % 10 == 0 then Sweep() end
end

------------------------------------------------------------
-- Events
------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED",
                     "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_FACTION", "UNIT_FLAGS" }) do
    pcall(ev.RegisterEvent, ev, e)
end

function ns.OnOtherPlateEvent(event, unit)
    if type(unit) ~= "string" or not unit:find("^nameplate") then return end
    if event == "NAME_PLATE_UNIT_ADDED" then
        local ok, plate = pcall(NP.ForUnit, unit)
        if ok then Activate(unit, plate) end
        return
    end
    local m = byToken[unit]
    if event == "NAME_PLATE_UNIT_REMOVED" then
        if m then Deactivate(m) end
    elseif not m then
        return
    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        if m.shown then UpdateHealth(m) end
    elseif event == "NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED" then
        Evaluate(m)
    else                                                   -- name / level / faction changed
        if m.shown then UpdateLook(m) end
    end
end
ev:SetScript("OnEvent", function(_, event, unit) ns.Safe(ns.OnOtherPlateEvent, event, unit) end)

-- (used by DevTools/smoke_test.py)
function ns.OtherPlateFrames(token)
    local m = byToken[token]
    return m and m.root, m
end

-- /cr otherplates : why the minimal plates are (not) showing
function ns.DescribeOtherPlates()
    local c = ns.Cfg("otherplates")
    local active, shown, held = 0, 0, 0
    for _, m in pairs(byToken) do
        active = active + 1
        if m.shown then shown = shown + 1 end
        if m.held and #m.held > 0 then held = held + 1 end
    end
    local engine = #NP.All()
    return {
        "Other nameplates: " .. (c.enabled and "ON" or "OFF") .. " | offset " .. c.pos.x .. "," .. c.pos.y .. " | scale " .. c.scale
            .. " | hide default plates: " .. tostring(c.hideDefault),
        "  engine plates now: " .. engine .. " | tracked: " .. active .. " | shown: " .. shown
            .. " | engine plates we hold hidden: " .. held,
        "  the target's plate belongs to the Target plate while that is enabled (" .. tostring(ns.Cfg("targetplate").enabled) .. ")",
    }
end
