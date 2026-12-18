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
    if not p then return end
    local unit = b.unit
    if not API.Unit.Exists(unit) then ClearPrediction(p) return end
    if not pcall(ApplyPrediction, p, unit) then ClearPrediction(p) end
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
