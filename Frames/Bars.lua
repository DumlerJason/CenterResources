local ADDON, ns = ...

-- Health bar (+ incoming heal / shield overlays), power bar and the secondary resource pips.
-- Values from the API may be SECRET: they go straight into the bars, no comparing or maths.
local API = ns.API
local W = ns.Widgets
local SetBarValue, SetBarText = W.SetBarValue, W.SetBarText

function ns.UpdateHealth(b)
    if not b or not b.unit then return end
    
    local unit = b.unit
    if not API.Unit.Exists(unit) then
        SetBarValue(b.health, 1, 1)
        b.health.text:SetText("")
        ns.Safe(ns.UpdatePrediction, b)
        return
    end

    local cur, max = API.Health.Read(unit)
    --if issecretvalue and (issecretvalue(cur) or issecretvalue(max)) then return end
    SetBarValue(b.health, cur, max)
    -- local pct = GetPercent(UnitHealthPercent, cur, max,
    --     unit, true, CurveConstants and CurveConstants.ScaleTo100)
    SetBarText(b.health.text, cur, max)
    ns.Safe(ns.UpdatePrediction, b)
end

-- Prediction helpers, made once (no new functions per update). The whole read + set runs inside one pcall.
local function ClearPrediction(p)
    pcall(p.heal.SetValue, p.heal, 0)
    pcall(p.shield.SetValue, p.shield, 0)
end

local function ApplyPrediction(p, unit)
    local inc, abs = API.Health.ReadPrediction(unit, p.calc)
    local max = API.Health.Max(unit)
    SetBarValue(p.heal, inc, max)
    SetBarValue(p.shield, abs, max)
end

function ns.UpdatePrediction(b)
    local p = b and b.predict
    if not p or p.testing then return end         -- p.testing: /cr predict test is showing fixed values
    local unit = b.unit
    if not API.Unit.Exists(unit) then ClearPrediction(p) return end
    if not pcall(ApplyPrediction, p, unit) then ClearPrediction(p) end
end

-- /cr predict test [seconds]
-- Draws PROBES that do not depend on the clip frame, frame levels or StatusBars, and forces plain values into the overlays
-- (bright colours, heal = 20% of the bar, shield = 10%), ignoring the real prediction data for a while. Each piece answers one
-- question, so which ones you SEE tells where the problem is:
--   MAGENTA  top half of the health bar's rectangle (a plain texture on UIParent)        -> the health bar is where it should be
--   CYAN     20% of the bar, starting at the END OF THE HEALTH FILL (plain texture)      -> anchoring to the fill texture works
--   GREEN    the real heal overlay,  YELLOW the real shield overlay
-- The forced values ignore the clamping of real data, so the green piece can run past the bar end when health is above ~80%.
local probes = {}
local function Probe(id, r, g, bl, a)
    local f = probes[id]
    if not f then
        f = CreateFrame("Frame", nil, UIParent)
        f:SetFrameStrata("TOOLTIP")
        f.tex = f:CreateTexture(nil, "OVERLAY")
        f.tex:SetAllPoints()
        probes[id] = f
    end
    f.tex:SetColorTexture(r, g, bl, a)
    f:ClearAllPoints()
    return f
end

local function Info(f)                    -- visibility / size of a frame, safe against anything unreadable
    local ok, vis = pcall(f.IsVisible, f)
    local okw, w = pcall(f.GetWidth, f)
    local okh, h = pcall(f.GetHeight, f)
    local function N(okx, v) return okx and (API.IsSecret(v) and "secret" or (type(v) == "number" and string.format("%.1f", v) or tostring(v))) or "?" end
    return "visible=" .. (ok and tostring(vis) or "?") .. " size=" .. N(okw, w) .. "x" .. N(okh, h)
end

function ns.PredictionTest(seconds)
    local out = {}
    seconds = tonumber(seconds) or 10
    local PR = ns.Style.PREDICT
    for _, unit in ipairs({ "player", "target" }) do
        local b = ns.blocks[unit]
        local p = b and b.predict
        if not p then
            out[#out + 1] = unit .. ": no overlays"
        else
            p.testing = true
            local ok, err = pcall(function()
                local L = tonumber(b.health:GetWidth()) or 100
                local rev = b.health:GetReverseFill() and true or false
                local tex = b.health:GetStatusBarTexture()
                local scale = (tonumber(b.root:GetEffectiveScale()) or 1) / (tonumber(UIParent:GetEffectiveScale()) or 1)
                -- magenta: the health bar's rectangle (top half)
                local m = Probe(unit .. "M", 1, 0, 1, 0.8)
                m:SetScale(scale)
                m:SetPoint("TOPLEFT", b.health, "TOPLEFT", 0, 0)
                m:SetPoint("BOTTOMRIGHT", b.health, "RIGHT", 0, 0)
                m:Show()
                -- cyan: starts at the end of the health fill (bottom half)
                local c = Probe(unit .. "C", 0, 1, 1, 0.8)
                c:SetScale(scale)
                c:SetWidth(L * 0.2)
                if rev then
                    c:SetPoint("TOPRIGHT", tex, "RIGHT", 0, 0)
                    c:SetPoint("BOTTOMRIGHT", tex, "BOTTOMLEFT", 0, 0)
                else
                    c:SetPoint("TOPLEFT", tex, "RIGHT", 0, 0)
                    c:SetPoint("BOTTOMLEFT", tex, "BOTTOMRIGHT", 0, 0)
                end
                c:Show()
                -- the real overlays, bright and with plain values
                p.heal:SetStatusBarColor(0, 1, 0, 1)
                p.shield:SetStatusBarColor(1, 1, 0, 1)
                p.heal:SetMinMaxValues(0, 100);   p.heal:SetValue(20)
                p.shield:SetMinMaxValues(0, 100); p.shield:SetValue(10)
            end)
            out[#out + 1] = unit .. ": " .. (ok and ("probes + forced overlays for " .. seconds .. "s" .. "") or ("ERROR " .. tostring(err)))
            if ok then
                out[#out + 1] = "  health bar: " .. Info(b.health) .. " | clip: " .. Info(p.clip)
                out[#out + 1] = "  heal overlay: " .. Info(p.heal) .. " | shield overlay: " .. Info(p.shield)
            end
            local function Done()
                pcall(function()
                    p.testing = nil
                    if probes[unit .. "M"] then probes[unit .. "M"]:Hide() end
                    if probes[unit .. "C"] then probes[unit .. "C"]:Hide() end
                    p.heal:SetStatusBarColor(PR.healColor[1], PR.healColor[2], PR.healColor[3], PR.healColor[4])
                    p.shield:SetStatusBarColor(PR.shieldColor[1], PR.shieldColor[2], PR.shieldColor[3], PR.shieldColor[4])
                end)
                ns.Safe(ns.UpdatePrediction, b)
            end
            if C_Timer and C_Timer.After then C_Timer.After(seconds, Done) else Done() end
        end
    end
    out[#out + 1] = "Look for: MAGENTA (health bar top half), CYAN (20% from the end of the health fill), GREEN (heal overlay), YELLOW (shield overlay)."
    return out
end

function ns.UpdatePower(b)
    if not b then return end

    local unit = b.unit
    if not API.Unit.Exists(unit) then
        SetBarValue(b.power, 1, 1)
        b.power.text:SetText("")
        b.power:SetStatusBarColor(0.3, 0.4, 0.9)
        b.power:Show()
        return
    end
    if not API.Power.HasPower(unit) then
        b.power:Hide()
        return
    end
    b.power:Show()
    local pType, token, cur, max = API.Power.Read(unit)
    SetBarValue(b.power, cur, max)
    local c = API.Power.BarColor(pType, token)
    if c then b.power:SetStatusBarColor(c.r, c.g, c.b) else b.power:SetStatusBarColor(0.5, 0.5, 0.5) end
    SetBarText(b.power.text, cur, max)
end

function ns.UpdateSecondary(b)
    if not b.sec then return end
    if not ns.DB.general.secondaryEnabled then b.sec:Hide(); return end
    local t, n = API.Power.FindSecondary()
    if not t then b.sec:Hide(); return end
    b.sec:Show()
    if b.secN ~= n or b.secSize ~= ns.DB.general.secondarySize or b.secType ~= t then
        ns.LayoutPips(b, n, t)
    end
    local cur = API.Power.SecondaryCurrent(t)
    for i = 1, n do b.pips[i]:SetValue(cur) end
end
