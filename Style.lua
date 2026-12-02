local ADDON, ns = ...

-- Constants only: artwork sizes, colours, and the glow / prediction / badge settings.
-- Other files read these through ns.Style (e.g. local ART = ns.Style.ART).
local S = ns.Style

local PVP_COLORS = {
    Horde    = { 0.85, 0.15, 0.15 },
    Alliance = { 0.20, 0.45, 0.95 },
    FFA      = { 1.00, 0.60, 0.10 },
    default  = { 0.80, 0.80, 0.80 },
}

-- Portrait artwork. All four files are 256x256 with a transparent margin around the shape
-- (room for a future glow). Insets are in texels of the 256 canvas.
local ART = {
    size        = 256,
    ringInset   = 16,   -- portrait_ring.tga: transparent margin on each side
    borderInset = 12,   -- portrait_border.tga: transparent margin on each side
    -- Which inset should land exactly on the portrait diameter D (portraitSize)? Using the
    -- border's means the outer edge of the frame sits on D, which is where the status badges
    -- are placed. All files share one canvas size, so they stay aligned with each other.
    fitInset    = 12,
    ring   = "portrait_ring",
    border = "portrait_border",
    mask   = "portrait_mask",
    portraitScale = 0.92,                       -- portrait + mask + backdrop size vs. the canvas (smaller = more of the frame shows)
    portraitZoom  = 1.10,   -- 1.0 = whole portrait image, 1.2 = zoomed in 20% (crops the edges)
    portraitShift = 0.05,   -- + moves the image DOWN inside the frame, - moves it up (fraction of the image height)
    borderColor   = { 1.00, 0.82, 0.00, 1 },    -- Blizzard-style gold
    showBorder   = false,                -- portrait_border.tga hidden; set true to bring it back
    backingColor = { 0, 0, 0, 0.6 },     -- black backing circle, same opacity as the bar backdrops
    backingPad   = 4,                    -- extra pixels of black around the portrait edge    
}

-- Combat glow (player frame only): see the rules above ns.UpdateGlow; every transition takes GLOW.fade.
--   ring_glow.tga is 16px larger than portrait_ring.tga on each axis (272 vs 256 canvas).
--   bar_glow.tga (272x32) is drawn as an 8px-edge 9-slice around each bar: the corners stay 8x8 real
--   pixels, the edges stretch along the bar, and the transparent centre is skipped.
local GLOW = {
    fade     = 0.15,                       -- seconds to fade in and out
    color    = { 1.00, 0.00, 0.00 },
    ringFile = "ring_glow",  ringSize = 272,           -- ring canvas size ART.size = 256
    barFile  = "bar_glow",   barTexW = 272, barTexH = 32, barEdge = 8,   -- 272x32; visible glow band is 8px on every side, interior transparent
    units    = { player = true },          -- player frame only
}

-- Incoming heals and shields (absorbs), drawn as translucent overlays on the health bar.
--   Incoming heals start where the current health ends (clamped to the missing health).
--   Shields: shieldStyle "end"      = drawn from the OUTER end of the bar inwards (always visible, even at full health)
--            shieldStyle "attached" = drawn after health + incoming heals (hidden when health is full)
local PREDICT = {
    units       = { player = true, target = true },
    healColor   = { 1.00, 1.00, 1.00, 0.40 },     -- translucent white
    shieldColor = { 1.00, 0.97, 0.70, 0.50 },     -- translucent light yellow / white
    shieldStyle = "end",
}

-- Faction emblems drawn ON TOP of the coloured Pip.tga disc.
local PVP_ICONS = {
    Horde    = "Interface\\TargetingFrame\\UI-PVP-Horde",
    Alliance = "Interface\\TargetingFrame\\UI-PVP-Alliance",
    FFA      = "Interface\\TargetingFrame\\UI-PVP-FFA",
}
local PVP_TC = { 0, 0.609375, 0, 0.640625 }

-- Status badge ("pip") artwork. Both files are 64x64 with a transparent margin; insets in texels.
local PIP = {
    size        = 64,
    bgInset     = 18,   -- pip_background.tga margin
    borderInset = 12,   -- pip_border.tga margin
    fitInset    = 12,   -- the border's outer edge defines the badge diameter
    bg     = "pip_background",
    border = "pip_border",
    borderColor = ART.borderColor,
}
-- how big the background disc is relative to the badge's outer (border) diameter
PIP.discRatio = (PIP.size - 2 * PIP.bgInset) / (PIP.size - 2 * PIP.fitInset)


-- Background colour (r, g, b, a) of every badge except PvP (which is faction-coloured).
local BADGE_BG = { 0, 0, 0, 1 }     -- fully opaque so nothing shows through a badge

-- Look of the custom nameplates (Frames/UnitPlate.lua: the Target and Target of Target plates), in pixels, before the
-- per-layout scale.
-- Layout: [portrait + small level pip under it] [health bar], power bar under the health bar, name under the
-- bars, debuff row above the health bar, buff row under the name (both rows start at the left, grow right).
local PLATE = {
    portraitSize = 33, -- portrait diameter (2.12.0: 22; +50% in 2.12.1)
    portraitGap  = 2,  -- space between the portrait and the bars
    pipSize  = 12.8,  -- outer diameter of the small level pip under the portrait (2.12.0: 16; -20% in 2.12.1)
    pipDrop  = 0.2,   -- the pip sits this fraction of its own diameter BELOW the portrait's bottom edge
    barW     = 110,   -- about a standard nameplate
    barH     = 12,
    powerH   = 5,
    gap      = 2,     -- space between the health bar and the power bar
    levelFont = 8,
    nameFont  = 10,   -- the name sits under the bars
    nameGap   = 2,
    auraSize = 18,    -- aura icon size (timer / stack text are 40% of it)
    auraGap  = 2,
    auraTimerFont  = 10,   -- timer number drawn ON the icon (white, no "s")
    auraTimerLimit = 15,   -- ...and only when this many seconds or fewer remain
    auraMax  = 6,     -- icons per row (debuffs, buffs)
    auraLift = 3,     -- space between the health bar and the debuff row above it
    buffGap  = 3,     -- space between the name and the buff row under it
}

-- Minimal plate for every OTHER unit (Frames/OtherPlates.lua): name (left) + small level pip (right), a thin health bar
-- underneath. Name font, pip size and level font come from PLATE so all plates match.
local MINI = {
    width  = 110,    -- the same as a standard nameplate / the big plates' bar width
    nameH  = 12,     -- height of the name row (the text itself starts textTop below its top)
    textTop = 2,     -- distance from the top of the name row to the top of the letters: the level pip's top is level with this
    barH   = 4,      -- the narrow health bar; its BOTTOM edge is level with the bottom of the level pip
    pipGap = 3,      -- space between the name and the pip (the health bar ends where the name ends, i.e. before the pip)
}

S.PLATE      = PLATE
S.MINI       = MINI
S.TOTPLATE   = PLATE      -- old name
S.PVP_COLORS = PVP_COLORS
S.ART        = ART
S.GLOW       = GLOW
S.PREDICT    = PREDICT
S.PVP_ICONS  = PVP_ICONS
S.PVP_TC     = PVP_TC
S.PIP        = PIP
S.BADGE_BG   = BADGE_BG
