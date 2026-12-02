local ADDON, ns = ...

-- Health and heal prediction.
-- Health values can be SECRET in combat: they are only ever passed straight into StatusBar /
-- FontString APIs. Nothing here (or in the callers) may compare or calculate with them.
local H = {}
ns.API.Health = H

-- Current and maximum health of a unit.
function H.Read(unit)
    return UnitHealth(unit), UnitHealthMax(unit)
end

H.Max = UnitHealthMax

------------------------------------------------------------
-- Incoming heals and shields (Midnight-style heal prediction)
--   UnitGetDetailedHealPrediction fills a UnitHealPredictionCalculator; its results may be SECRET
--   values, so they go straight into StatusBar:SetValue (no arithmetic, no comparisons).
--   Fallback when the calculator is missing: UnitGetIncomingHeals / UnitGetTotalAbsorbs.
------------------------------------------------------------
-- shieldAttached: true  = absorbs are clamped to the MISSING health ("attached" style)
--                 false = absorbs are clamped to the MAXIMUM health ("end" style)
function H.MakePredictionCalculator(shieldAttached)
    if not (CreateUnitHealPredictionCalculator and UnitGetDetailedHealPrediction) then return nil end
    local ok, calc = pcall(CreateUnitHealPredictionCalculator)
    if not ok or not calc then return nil end
    if Enum then
        local hm, am = Enum.UnitIncomingHealClampMode, Enum.UnitDamageAbsorbClampMode
        if hm then pcall(function() calc:SetIncomingHealClampMode(hm.MissingHealth) end) end
        if am then
            pcall(function()
                calc:SetDamageAbsorbClampMode(shieldAttached and am.MissingHealth or am.MaximumHealth)
            end)
        end
    end
    return calc
end

-- Returns incoming heals, damage absorbs (possibly secret). May raise an error: call inside a pcall.
function H.ReadPrediction(unit, calc)
    local inc, abs
    if calc then
        UnitGetDetailedHealPrediction(unit, nil, calc)
        inc = calc:GetIncomingHeals()          -- 1st return = all incoming heals
        abs = calc:GetDamageAbsorbs()          -- 1st return = amount
    else
        inc = UnitGetIncomingHeals(unit)
        abs = UnitGetTotalAbsorbs(unit)
    end
    return inc, abs
end

-- /cr predict : what the heal prediction APIs report on this client
function ns.DescribePrediction()
    local out = {}
    local function Add(s) out[#out + 1] = s end
    Add("CreateUnitHealPredictionCalculator: " .. tostring(CreateUnitHealPredictionCalculator ~= nil))
    Add("UnitGetDetailedHealPrediction: " .. tostring(UnitGetDetailedHealPrediction ~= nil))
    Add("UnitGetIncomingHeals: " .. tostring(UnitGetIncomingHeals ~= nil) .. ", UnitGetTotalAbsorbs: " .. tostring(UnitGetTotalAbsorbs ~= nil))
    Add("Enum.UnitIncomingHealClampMode: " .. tostring(Enum and Enum.UnitIncomingHealClampMode ~= nil) ..
        ", Enum.UnitDamageAbsorbClampMode: " .. tostring(Enum and Enum.UnitDamageAbsorbClampMode ~= nil))
    for _, unit in ipairs({ "player", "target" }) do
        local b = ns.blocks[unit]
        if not b or not b.predict then
            Add(unit .. ": no overlay")
        else
            Add(unit .. ": calculator " .. (b.predict.calc and "created" or "NOT available (fallback APIs)") ..
                ", shield style " .. ns.Style.PREDICT.shieldStyle)
            if b.predict.calc and UnitExists(unit) then
                local ok, err = pcall(UnitGetDetailedHealPrediction, unit, nil, b.predict.calc)
                Add("  UnitGetDetailedHealPrediction: " .. (ok and "ok" or ("ERROR " .. tostring(err))))
                if ok then
                    local ok2, secret = pcall(function() return b.predict.calc:HasSecretValues() end)
                    Add("  HasSecretValues: " .. (ok2 and tostring(secret) or "n/a"))
                end
            end
        end
    end
    return out
end
