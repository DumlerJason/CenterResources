local ADDON, ns = ...

-- Target NAMEPLATE: replaces the look of the engine's nameplate for your target with the custom plate (portrait,
-- level pip, health / power bars, name, debuff row, buff row), MIRRORED: portrait on the right, aura rows start
-- next to the portrait and grow left. See Frames/UnitPlate.lua for the layout and behaviour.
--   * Our frame is anchored (centre on centre) to the engine's target plate and follows it. Settings in
--     ns.Cfg("targetplate"): enabled, hideDefault (hide the engine's own plate), scale, pos = offset in pixels.
--   * When the target has a target, the Target plate and the ToT plate are centred as a PAIR over the engine plate
--     (the Target plate moves right by half the ToT plate's width + gap); pos is then the offset of the pair.
--   * hideDefault = alpha 0 on the engine plate's UnitFrame (restored when our plate is not showing). If the plate
--     cannot be hidden on some client you simply see both: turn the option off, or tell us (/cr targetplate).
--   * The Target of Target plate hangs on THIS plate's left edge while it is showing (Frames/TotPlate.lua).
local P = ns.NewUnitPlate({
    key         = "targetplate",
    unit        = "target",
    frameName   = "CenterResourcesTargetPlate",
    frameLevel  = ns.Style.PLATE.levelTarget,   -- always above the generic plates
    label       = "Target plate",
    mirrored    = true,
    selfPoint   = "CENTER",
    anchorPoint = "CENTER",
    getAnchor   = function() return ns.EngineTargetPlate() end,
    -- With a target of target the Target plate and the ToT plate (which hangs on its left edge) are centred TOGETHER
    -- over the engine plate: move the Target plate right by half of (ToT width + the gap between the two plates).
    -- Without a target of target the Target plate is centred alone.
    getShift    = function()
        local tot = ns.TotPlate
        if not (tot and tot.WouldShow()) then return 0 end
        local gap = -ns.Cfg("totplate").pos.x          -- the ToT offset is negative = a gap to the left
        return (tot.Width() + gap) / 2
    end,
    hidesEngine = true,
    dirtyEvents = { PLAYER_TARGET_CHANGED = true },
    castbar     = "castbar",        -- the target's cast bar, under the buff row (or the name when no buffs)
})
ns.TargetPlate = P

function ns.UpdateTargetPlate(force) P.Update(force) end
function ns.DescribeTargetPlate() return P.Describe() end
function ns.TargetPlateFrames() return P.Frames() end
