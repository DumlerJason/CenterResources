local ADDON, ns = ...

local blocks = ns.blocks

-- Full refresh of every frame, and the combat-safe wrapper (changes queue until combat ends).
-- Update flow: ns.RefreshAll -> per block: bar textures, LayoutBlock, ApplyLock, ApplyBlizzard, UpdateBlock.
-- Unit events (Main.lua) call the individual ns.Update* functions for the matching block.

function ns.UpdateBlock(b)
    ns.Safe(ns.UpdateGlow, b)
    ns.Safe(ns.UpdateColors, b)
    ns.Safe(ns.UpdateHealth, b)
    ns.Safe(ns.UpdatePower, b)
    ns.Safe(ns.UpdatePortrait, b)
    ns.Safe(ns.UpdateInfo, b)
    ns.Safe(ns.UpdateIcons, b)
    ns.Safe(ns.UpdateSecondary, b)
    ns.Safe(ns.UpdateHappiness, b)
    ns.Safe(ns.UpdateAuras, b)
end

function ns.RefreshAll()
    local path = ns.Widgets.BarPath()
    for _, unit in ipairs(ns.UNITS) do
        local b = blocks[unit]
        if b then
            ns.Widgets.SetBarTexture(b.health, path)
            ns.Widgets.SetBarTexture(b.power, path)
            ns.Safe(ns.LayoutBlock, b)
            ns.Safe(ns.ApplyLock, b)
            ns.Safe(ns.ApplyBlizzard, unit)
            if b.sec then b.secN = nil end -- force pip relayout
            ns.UpdateBlock(b)
        end
    end
    for _, e in ipairs(ns.CastBarEntries) do ns.Widgets.SetBarTexture(e.bar, path) end     -- cast bars follow the bar style too
    ns.Safe(ns.ApplyAuraBars)
    ns.Safe(ns.ApplyCombatText)
    ns.Safe(ns.UpdateNamePanel)
    ns.Safe(ns.UpdateUnitPlates, true)     -- Target plate, then the Target of Target plate that hangs on it
    ns.UpdateAlpha()
end

function ns.Refresh()
    if ns.API.InCombatLockdown() then
        if not ns.pendingRefresh then
            ns.Print("in combat - changes will apply when combat ends.")
        end
        ns.pendingRefresh = true
        return
    end
    ns.RefreshAll()
end
