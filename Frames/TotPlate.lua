local ADDON, ns = ...

-- Target of Target NAMEPLATE: the custom plate (Frames/UnitPlate.lua) for your target's target, drawn to the LEFT of
-- the target's plate: portrait on the left, bars, name, debuff row above, buff row below, rows grow right.
--   * It hangs on the custom Target plate (Frames/TargetPlate.lua) while that is showing, otherwise directly on the
--     engine's target plate. Offset / scale are per Edit Mode layout in ns.Cfg("totplate").
--   * Hidden when there is no usable plate, or the target has no target (shown as a preview while unlocked).
local P = ns.NewUnitPlate({
    key         = "totplate",
    unit        = "targettarget",
    frameName   = "CenterResourcesTotPlate",
    frameLevel  = ns.Style.PLATE.levelTot,      -- above the generic plates, below the Target plate
    label       = "Target of Target plate",
    mirrored    = false,
    selfPoint   = "RIGHT",
    anchorPoint = "LEFT",
    getAnchor   = function()
        local tp = ns.TargetPlate
        if tp and tp.IsShown() then return tp.GetRoot() end
        return ns.EngineTargetPlate()
    end,
    dirtyEvents = { PLAYER_TARGET_CHANGED = true, UNIT_TARGET = true },
})
ns.TotPlate = P

-- names used by the options, slash commands and tests
function ns.UpdateTotPlate(force) P.Update(force) end
function ns.UpdateTotPlateData(exists) P.UpdateData(exists) end
function ns.UpdateTotPlateInfo(exists) P.UpdateInfo(exists) end
function ns.UpdateTotPlateAuras() P.UpdateAuras() end
function ns.DescribeTotPlate() return P.Describe() end
function ns.TotPlateFrames() return P.Frames() end
