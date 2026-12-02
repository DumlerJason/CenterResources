local ADDON, ns = ...

-- "Custom nameplates" (first step): a plain list of the OTHER enemy mobs' names, anchored above the
-- target's nameplate (above its aura container). White text, no background.
-- Option: ns.DB.nameplates.enabled (Options > General, or /cr mobs on|off).
-- Names are passed straight into FontStrings (they may be secret in combat); nothing is sorted,
-- compared or merged by name.
local API, Logic = ns.API, ns.Logic
local NP, U = API.NamePlate, API.Unit

local ROW_H = 14
local frame
local rows = {}
local last = { shown = 0, total = 0, anchor = "-", err = nil, secretNames = 0 }

local function Build()
    frame = CreateFrame("Frame", "CenterResourcesMobList", UIParent)
    frame:SetFrameStrata("MEDIUM")
    frame:Hide()
end

-- Add a new row for display, or return an existing one. Rows are reused to avoid creating/destroying frames.
local function Row(i, width)
    local r = rows[i]
    if not r then
        r = ns.Widgets.MakeText(frame, ns.DB.nameplates.fontSize)
        r:SetJustifyH("CENTER")
        rows[i] = r
    end
    r:SetWidth(width)
    return r
end

-- Update the list of mobs above the target's nameplate. Called on a timer, or when the target changes.
function ns.UpdateMobList()
    if not frame then Build() end
    local cfg = ns.DB and ns.DB.nameplates
    if not cfg or not cfg.enabled then frame:Hide() return end

    local tokens, targetPlate, total = Logic.CollectMobs(cfg.maxRows)
    last.total, last.shown, last.secretNames, last.err = total, 0, 0, nil
    if not targetPlate or total == 0 then frame:Hide() return end

    local n = #tokens
    local more = total - n
    local count = n + (more > 0 and 1 or 0)
    local w = cfg.width

    for i = 1, n do
        local r = Row(i, w)
        r:ClearAllPoints()
        r:SetPoint("BOTTOM", frame, "BOTTOM", 0, (count - i) * ROW_H)
        local ok, name = pcall(U.Name, tokens[i])
        if ok then
            if API.IsSecret(name) then last.secretNames = last.secretNames + 1 end
            pcall(r.SetText, r, name)
        else
            r:SetText("")
        end
        r:Show()
    end
    if more > 0 then
        local r = Row(count, w)
        r:ClearAllPoints()
        r:SetPoint("BOTTOM", frame, "BOTTOM", 0, 0)
        r:SetText("+" .. more .. " more")
        r:Show()
    end
    for i = count + 1, #rows do rows[i]:Hide() end

    frame:SetSize(w, count * ROW_H)
    local anchor, kind = NP.TopAnchor(targetPlate)
    last.anchor = kind
    frame:ClearAllPoints()
    local ok, err = pcall(frame.SetPoint, frame, "BOTTOM", anchor, "TOP", 0, cfg.yOffset)
    if not ok then
        last.err = tostring(err)
        frame:Hide()
        return
    end
    last.shown = count
    frame:Show()
end

-- Many plate events can arrive together: update once, on the next frame.
local pending = false
function ns.RequestMobList()
    if pending then return end
    local cfg = ns.DB and ns.DB.nameplates
    if not (cfg and cfg.enabled) and not (frame and frame:IsShown()) then return end
    pending = true
    C_Timer.After(0, function()
        pending = false
        ns.Safe(ns.UpdateMobList)
    end)
end

-- /cr mobs : what the client lets us do right now. Run it in and out of combat.
function ns.DescribeMobList()
    local cfg = ns.DB.nameplates
    local function S(v) if API.IsSecret(v) then return "<secret>" end return tostring(v) end
    local out = {}
    out[#out + 1] = "custom nameplates: " .. (cfg.enabled and "ON" or "OFF")
        .. " | y offset " .. cfg.yOffset .. " | max rows " .. cfg.maxRows
        .. " | combat lockdown: " .. tostring(API.InCombatLockdown())
    local tp = NP.ForUnit("target")
    out[#out + 1] = "target plate: " .. (tp and ("found" .. (NP.IsForbidden(tp) and " (FORBIDDEN)" or "")) or "none")
    local plates = NP.All()
    out[#out + 1] = "visible plates: " .. #plates .. " | listed enemies: " .. last.total
        .. " | rows shown: " .. last.shown .. " | anchored to: " .. last.anchor
    out[#out + 1] = "secret names in last update: " .. last.secretNames
    if last.err then out[#out + 1] = "SetPoint FAILED: " .. last.err end
    for i = 1, math.min(#plates, 5) do
        local plate = plates[i]
        local token = NP.UnitToken(plate)
        local line = "  plate " .. i .. ": " .. tostring(token) .. (plate == tp and " (target)" or "")
        if token then
            local ok, name = pcall(U.Name, token)
            line = line .. " | name " .. (ok and S(name) or "ERROR")
            local ok2, atk = pcall(U.CanAttack, "player", token)
            line = line .. " | attackable " .. (ok2 and S(atk) or "ERROR")
        end
        out[#out + 1] = line
    end
    return out
end
