local ADDON, ns = ...

local TARGET_FOCUS = { "target", "focus" }   -- made once; never changed (so sharing it is safe)

-- Timers. Started once from Main.lua (ADDON_LOADED).
--   * pet happiness: changes slowly and event support varies, so it is re-checked every 2s
--   * 0.1s ticker : things that have no (reliable) event - target / focus name and level colours,
--                   the player's glow, and the whole target of target frame.
-- NOTE for the nameplate work: a ticker per nameplate would not scale (up to 40 plates). Nameplates
-- should be event driven (NAME_PLATE_UNIT_ADDED / UNIT_* events), not added to this ticker.
function ns.StartTickers()
    -- happiness changes slowly and event support varies, so also re-check every couple of seconds
    C_Timer.NewTicker(2, function()
        local pb = ns.blocks.pet
        if pb and pb.root:IsShown() then ns.Safe(ns.UpdateHappiness, pb) end
    end)

    -- The target of target frame is driven ONLY by this timer (no unit events). Every 0.1s, while
    -- the frame is shown, it re-reads everything except auras. Auras are drawn by the engine's
    -- own aura container, which is set up when the frame shows (OnShow -> UpdateBlock).
    C_Timer.NewTicker(0.1, function()
        -- Target name/level colours depend on combat and PvP flag state, which change without a
        -- dedicated event; refresh the target's name/level here too (cheap).
        for _, key in ipairs(TARGET_FOCUS) do
            local fb = ns.blocks[key]
            if fb and fb.root:IsShown() then
                ns.Safe(ns.UpdateInfo, fb)
                ns.Safe(ns.UpdateColors, fb)
            end
        end
        local pb = ns.blocks.player
        if pb and pb.root:IsShown() then ns.Safe(ns.UpdateGlow, pb) end
        ns.Safe(ns.UnitPlatesTick)   -- the Target and Target of Target nameplates (two frames, not per plate)
        local tb = ns.blocks.targettarget
        if tb and tb.root:IsShown() then
            ns.Safe(ns.UpdateColors, tb)
            ns.Safe(ns.UpdateHealth, tb)
            ns.Safe(ns.UpdatePower, tb)
            ns.Safe(ns.UpdatePortrait, tb)
            ns.Safe(ns.UpdateInfo, tb)
            ns.Safe(ns.UpdateIcons, tb)
        end
    end)
end
