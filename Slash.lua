local ADDON, ns = ...

------------------------------------------------------------
-- Slash commands
------------------------------------------------------------
SLASH_CENTERRESOURCES1 = "/cr"
SLASH_CENTERRESOURCES2 = "/centerres"
SlashCmdList["CENTERRESOURCES"] = function(msg)
    if not ns.DB then return end
    local cmd, arg1, arg2 = (msg or ""):lower():match("^(%S*)%s*(%S*)%s*(%S*)")

    if cmd == "" or cmd == "options" or cmd == "config" then
        ns.OpenOptions()
    elseif cmd == "unlock" then
        ns.DB.general.locked = false; ns.Refresh(); ns.RefreshOptions()
        ns.Print("unlocked - drag the green boxes, then /cr lock")
    elseif cmd == "lock" then
        ns.DB.general.locked = true; ns.Refresh(); ns.RefreshOptions()
        ns.Print("locked")
    elseif cmd == "reset" then
        ns.RestoreCombatTextCVars()      -- first: wiping loses the values to put back
        wipe(ns.DB); ns.CopyDefaults(ns.DEFAULTS, ns.DB)
        ns.Refresh(); ns.RefreshOptions()
        ns.Print("all settings reset")
    elseif cmd == "pet" then
        for _, line in ipairs(ns.DescribeHappiness()) do ns.Print(line) end
    elseif cmd == "auras" then
        for _, line in ipairs(ns.DescribeAuraState()) do ns.Print(line) end
    elseif cmd == "predict" then
        if arg1 == "test" then
            for _, line in ipairs(ns.PredictionTest(arg2)) do ns.Print(line) end
        elseif arg1 and arg1 ~= "" then
            ns.Print("unknown /cr predict option '" .. arg1 .. "' (use /cr predict or /cr predict test [seconds])")
        else
            for _, line in ipairs(ns.DescribePrediction()) do ns.Print(line) end
        end
    elseif cmd == "layout" then
        ns.Print("current Edit Mode layout: " .. tostring(ns.layoutKey))
    elseif cmd == "plates" or cmd == "mobs" then
        -- /cr plates          what the client reports for the plates right now (run it in and out of combat)
        -- /cr plates on|off   the nameplate list panel
        -- /cr plates reset    put the panel back at its default position
        local cfg = ns.DB.nameplates
        if arg1 == "on" or arg1 == "off" then
            cfg.enabled = (arg1 == "on")
            ns.UpdateNamePanel(); ns.RefreshOptions()
            ns.Print("nameplate list panel " .. arg1)
        elseif arg1 == "reset" then
            local d, p = ns.DEFAULTS.units.plates.pos, ns.GetPos("plates")
            p.x, p.y = d.x, d.y
            ns.UpdateNamePanel()
            ns.Print("nameplate list panel position reset")
        else
            for _, line in ipairs(ns.DescribeNamePanel()) do ns.Print(line) end
        end
    elseif cmd == "totplate" or cmd == "targetplate" or cmd == "otherplates" then
        -- /cr totplate | /cr targetplate           why that nameplate is (not) showing
        --        ... on|off                        show / hide it (this Edit Mode layout)
        --        ... reset                         default offset and scale
        --        ... force                         skip the "is the engine plate usable" check (until /reload)
        --        ... default on|off                (targetplate only) hide / show the engine's own target plate
        local key = cmd
        local label = ({ totplate = "Target of Target nameplate", targetplate = "Target nameplate",
                         otherplates = "Other nameplates" })[cmd]
        local c = ns.Cfg(key)
        if arg1 == "on" or arg1 == "off" then
            c.enabled = (arg1 == "on")
            ns.UpdateUnitPlates(true); ns.RefreshOptions()
            ns.Print(label .. " " .. arg1)
        elseif arg1 == "default" and key ~= "totplate" and (arg2 == "on" or arg2 == "off") then
            c.hideDefault = (arg2 == "on")
            ns.UpdateUnitPlates(true); ns.RefreshOptions()
            ns.Print("default nameplates (" .. label .. ") " .. (c.hideDefault and "hidden" or "shown"))
        elseif arg1 == "force" then
            ns.SetPlateForce(true)
            ns.Print(label .. ": plate usability check skipped (until /reload). /cr " .. cmd .. " to see the result")
        elseif arg1 == "reset" then
            local d = ns.DEFAULTS.units[key]
            c.pos.x, c.pos.y, c.scale = d.pos.x, d.pos.y, d.scale
            ns.UpdateUnitPlates(true); ns.RefreshOptions()
            ns.Print(label .. " position reset")
        else
            local lines = (cmd == "totplate" and ns.DescribeTotPlate())
                or (cmd == "targetplate" and ns.DescribeTargetPlate()) or ns.DescribeOtherPlates()
            for _, line in ipairs(lines) do ns.Print(line) end
        end
    elseif cmd == "mem" then
        -- memory now, then after a full garbage collection: if it drops back, the growth was garbage (normal);
        -- if it stays high and keeps ratcheting up over several runs, something is being kept (a leak)
        local before = ns.API.AddonMemoryKB()
        if not before then ns.Print("memory: the client does not report addon memory") return end
        collectgarbage("collect")
        local after = ns.API.AddonMemoryKB() or before
        ns.Print(string.format("memory: %.0f KB now, %.0f KB after a full collection (%.0f KB was garbage).",
            before, after, before - after))
        ns.Print("  (the collection covers the whole UI, so it can cause a brief hitch)")
    elseif cmd == "elite" then
        -- what the elite pips see: the target's classification and where each kind's artwork comes from
        ns.Print("target classification: " .. tostring(ns.API.Unit.Classification("target"))
            .. " -> pip: " .. tostring(ns.Logic.EliteKind("target")))
        for _, kind in ipairs({ "gold", "silver" }) do
            local E = ns.Style.ELITE[kind]
            ns.Print("  " .. kind .. " artwork: " .. tostring(ns.Widgets.EliteSource(kind)) .. " (file " .. tostring(E.file)
                .. ", atlas " .. tostring(E.atlas) .. " exists: " .. tostring(ns.API.AtlasExists(E.atlas)) .. ")")
        end
    elseif cmd == "castbar" or cmd == "castbars" then
        for _, line in ipairs(ns.DescribeCastBars()) do ns.Print(line) end
    elseif cmd == "rangetest" then
        -- /cr rangetest [unit]   which range / visibility APIs give a usable answer on THIS client (unit defaults to target)
        -- Run it on a hostile target out of combat and again in combat, and on a nameplate unit (e.g. nameplate1).
        for _, line in ipairs(ns.API.Unit.RangeProbe(arg1 ~= "" and arg1 or "target")) do ns.Print(line) end
    elseif cmd == "textures" then
        -- /cr textures = preview window of every Textures2 file; /cr textures list = what the client reports for each
        if arg1 == "list" then
            for _, line in ipairs(ns.DescribeTextures()) do ns.Print(line) end
        else
            ns.Print("texture preview " .. (ns.ToggleTexturePreview() and "shown" or "hidden"))
        end
    elseif cmd == "bars" then
        for _, line in ipairs(ns.DescribeBars()) do ns.Print(line) end
    elseif cmd == "fct" then
        -- /cr fct          option state, how many events arrived, the engine's CVars
        -- /cr fct on|off   our numbers (off also puts the engine's numbers back)
        -- /cr fct test     sample numbers on the plates that are showing
        if arg1 == "on" or arg1 == "off" then
            ns.DB.general.combatText = (arg1 == "on")
            ns.Refresh(); ns.RefreshOptions()
            ns.Print("combat text " .. arg1)
        elseif arg1 == "test" then
            if not ns.TestCombatText() then ns.Print("combat text test: it must be on, and a target nameplate showing") end
        else
            for _, line in ipairs(ns.DescribeCombatText()) do ns.Print(line) end
        end
    elseif cmd == "errors" then
        ns.Print(ns.lastError and ("last error: " .. ns.lastError) or "no errors recorded")
    else
        ns.Print("/cr = settings, /cr unlock, /cr lock, /cr reset, /cr layout, /cr pet, /cr auras, /cr predict [test], /cr plates, /cr rangetest, /cr otherplates, /cr targetplate, /cr totplate, /cr castbar, /cr elite, /cr fct [on|off|test], /cr textures, /cr bars, /cr mem, /cr errors")
    end
end
