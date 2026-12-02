local ADDON, ns = ...

-- Nameplate list panel: every nameplate the client currently has, as "(level pip) name", in three
-- columns: mobs and enemies | players | others (friendly NPCs, pets). White names; the level sits in
-- the same pip the unit frames use, coloured like the target frame's level.
-- Lock / unlock, drag and per-layout position work like the unit frames (ns.DB.general.locked,
-- ns.Cfg("plates")). Option: ns.DB.nameplates.enabled (Options > General, or /cr plates on|off).
-- Names and levels go straight into FontStrings (they may be secret in combat).
local API, Logic = ns.API, ns.Logic
local U, NP = API.Unit, API.NamePlate
local PIP = ns.Style.PIP
local W = ns.Widgets

local ROW_H, HEADER_H = 18, 20
local TITLES = { "Mobs and enemies", "Players", "Others" }
local MIN_ROWS = 3          -- height while unlocked, so there is something to drag

local panel, overlay
local headers = {}
local rows = { {}, {}, {} }  -- rows[column][i] = { bg, level, name }
local moving = false
local last = { totals = { 0, 0, 0 }, shown = {} }

local function Build()
    panel = CreateFrame("Frame", "CenterResourcesNamePanel", UIParent)
    panel:SetFrameStrata("LOW")
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:RegisterForDrag("LeftButton")
    panel:EnableMouse(false)          -- only while unlocked, so it never blocks clicks on the world
    panel:Hide()

    for c = 1, 3 do
        local h = W.MakeText(panel, 12)
        h:SetJustifyH("LEFT")
        h:SetTextColor(1, 1, 1)
        h:SetText(TITLES[c])
        headers[c] = h
    end

    -- unlock overlay (same look as the unit frames')
    overlay = CreateFrame("Frame", nil, panel)
    overlay:SetAllPoints(panel)
    overlay:SetFrameLevel(panel:GetFrameLevel() + 8)
    local ot = overlay:CreateTexture(nil, "BACKGROUND")
    ot:SetAllPoints()
    ot:SetColorTexture(0.2, 1, 0.2, 0.18)
    overlay.label = W.MakeText(overlay, 12)
    overlay.label:SetPoint("BOTTOM", 0, 2)
    overlay.label:SetText("Nameplate list - drag to move")
    overlay:Hide()

    panel:SetScript("OnDragStart", function(self)
        if not ns.DB.general.locked and not API.InCombatLockdown() then
            moving = true
            self:StartMoving()
        end
    end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self:SetUserPlaced(false)
        moving = false
        W.SavePosition({ root = self, unit = "plates" })
    end)
end

local function Row(c, i)
    local r = rows[c][i]
    if not r then
        r = {}
        r.bg = W.MakeBadgeBG(panel)                      -- the unit frames' level pip
        r.level = W.MakeText(panel, math.max(8, math.floor(ns.DB.nameplates.fontSize * 0.75)))
        r.level:SetDrawLayer("OVERLAY", 3)
        r.name = W.MakeText(panel, ns.DB.nameplates.fontSize)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.name:SetTextColor(1, 1, 1)
        rows[c][i] = r
    end
    return r
end

local function PlaceRow(r, c, i, colW)
    local B = ROW_H - 2                                           -- pip diameter (outer edge)
    local C = B * PIP.size / (PIP.size - 2 * PIP.fitInset)        -- canvas size, as in Layout.lua
    local x = (c - 1) * colW + 2 + B / 2
    local y = -(HEADER_H + (i - 1) * ROW_H + ROW_H / 2)
    for _, t in ipairs({ r.bg, r.bg.border }) do
        t:ClearAllPoints()
        t:SetPoint("CENTER", panel, "TOPLEFT", x, y)
        t:SetSize(C, C)
    end
    r.level:ClearAllPoints()
    r.level:SetPoint("CENTER", panel, "TOPLEFT", x, y)
    r.name:ClearAllPoints()
    r.name:SetPoint("LEFT", panel, "TOPLEFT", x + B / 2 + 4, y)
    r.name:SetWidth(colW - B - 10)
end

local function HideRow(r)
    W.ShowBadge(r.bg, false)
    r.level:Hide()
    r.name:Hide()
end

function ns.UpdateNamePanel()
    if not panel then Build() end
    local cfg, g = ns.DB.nameplates, ns.DB.general
    local pc = ns.Cfg("plates")

    -- position / scale (not while the user is dragging it)
    panel:SetScale(pc.scale)
    if not moving then
        panel:ClearAllPoints()
        panel:SetPoint("CENTER", UIParent, "CENTER", pc.pos.x / pc.scale, pc.pos.y / pc.scale)
    end
    overlay:SetShown(not g.locked and cfg.enabled)
    panel:EnableMouse(not g.locked and cfg.enabled)
    if not cfg.enabled then panel:Hide() return end

    local columns, totals = Logic.CollectPlates(cfg.maxRows)
    last.totals = totals
    if g.locked and totals[1] + totals[2] + totals[3] == 0 then panel:Hide() return end

    local colW = cfg.colWidth
    local tallest = 0
    for c = 1, 3 do
        local tokens = columns[c]
        local n = #tokens
        local more = totals[c] - n
        headers[c]:ClearAllPoints()
        headers[c]:SetPoint("TOPLEFT", panel, "TOPLEFT", (c - 1) * colW + 4, -3)
        headers[c]:SetWidth(colW - 8)

        for i = 1, n do
            local r = Row(c, i)
            PlaceRow(r, c, i, colW)
            local token = tokens[i]
            local ok, name = pcall(U.Name, token)
            if ok then pcall(r.name.SetText, r.name, name) else r.name:SetText("") end
            pcall(r.level.SetText, r.level, Logic.PlateLevel(token))
            r.level:SetTextColor(Logic.LevelColor(token))
            W.ShowBadge(r.bg, true)
            r.level:Show()
            r.name:Show()
        end
        local count = n
        if more > 0 then
            count = n + 1
            local r = Row(c, count)
            PlaceRow(r, c, count, colW)
            W.ShowBadge(r.bg, false)
            r.level:Hide()
            r.name:SetText("+" .. more .. " more")
            r.name:Show()
        end
        for i = count + 1, #rows[c] do HideRow(rows[c][i]) end
        last.shown[c] = count
        if count > tallest then tallest = count end
    end

    if not g.locked then tallest = math.max(tallest, MIN_ROWS) end
    panel:SetSize(3 * colW, HEADER_H + math.max(tallest, 1) * ROW_H + 4)
    panel:Show()
end

-- (used by DevTools/smoke_test.py)
function ns.NamePanelFrames() return panel, overlay end

-- Many plate events can arrive together: update once, on the next frame.
local pending = false
function ns.RequestNamePanel()
    if pending then return end
    local cfg = ns.DB and ns.DB.nameplates
    if not (cfg and cfg.enabled) and not (panel and panel:IsShown()) then return end
    pending = true
    C_Timer.After(0, function()
        pending = false
        ns.Safe(ns.UpdateNamePanel)
    end)
end

-- Plate events come with a unit token; ignore every unit that is not a nameplate.
function ns.OnNamePanelEvent(event, unit)
    if type(unit) == "string" and unit:find("^nameplate") then ns.RequestNamePanel() end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_FACTION" }) do
    ev:RegisterEvent(e)
end
ev:SetScript("OnEvent", function(_, event, unit) ns.Safe(ns.OnNamePanelEvent, event, unit) end)

-- /cr plates : what the client reports right now. Run it with enemies, players and your pet nearby,
-- once out of combat and once in combat.
function ns.DescribeNamePanel()
    local cfg = ns.DB.nameplates
    local function S(v) if API.IsSecret(v) then return "<secret>" end return tostring(v) end
    local pos = ns.GetPos("plates")
    local out = {}
    out[#out + 1] = "nameplate list panel: " .. (cfg.enabled and "ON" or "OFF")
        .. " | " .. (ns.DB.general.locked and "locked" or "UNLOCKED")
        .. " | position " .. pos.x .. "," .. pos.y
        .. " | combat lockdown: " .. tostring(API.InCombatLockdown())
    local plates = NP.All()
    out[#out + 1] = "plates reported by the client: " .. #plates
        .. " | mobs " .. last.totals[1] .. ", players " .. last.totals[2] .. ", others " .. last.totals[3]
    for i = 1, math.min(#plates, 8) do
        local plate = plates[i]
        local token = NP.UnitToken(plate)
        local line = "  plate " .. i .. ": " .. tostring(token)
        if token then
            line = line .. " -> column " .. Logic.ClassifyPlate(token)
            local ok, name = pcall(U.Name, token)
            line = line .. " | name " .. (ok and S(name) or "ERROR")
            local ok2, lvl = pcall(U.Level, token)
            line = line .. " | level " .. (ok2 and S(lvl) or "ERROR")
            local ok3, ip = pcall(U.IsPlayer, token)
            line = line .. " | player " .. (ok3 and S(ip) or "ERROR")
            local ok4, atk = pcall(U.CanAttack, "player", token)
            line = line .. " | attackable " .. (ok4 and S(atk) or "ERROR")
            if API.SafeTrue(U.IsUnit, token, "pet") then line = line .. " | YOUR PET" end
        end
        out[#out + 1] = line
    end
    return out
end
