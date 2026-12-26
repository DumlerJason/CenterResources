local ADDON, ns = ...

-- Constants only: artwork sizes, colours, and the glow / prediction / badge settings.
-- Other files read these through ns.Style (e.g. local ART = ns.Style.ART).
local S = ns.Style

local PVP_COLORS = {
    Horde    = { 0.85, 0.15, 0.15 },
    Alliance = { 0.20, 0.45, 0.95 },
    FFA      = { 1.00, 0.60, 0.10 },
    default  = { 0.10, 0.10, 0.10 },
}

-- Portrait look settings (the portrait artwork itself is described by PORTRAIT below).
local ART = {
    portraitZoom  = 1.10,   -- 1.0 = whole portrait image, 1.2 = zoomed in 20% (crops the edges)
    portraitShift = 0.05,   -- + moves the image DOWN inside the frame, - moves it up (fraction of the image height)
    --borderColor   = { 1.00, 0.82, 0.00, 1 },    -- Blizzard-style gold (the pips' and the bars' border tint)
    borderColor   = { 0.0, 0.0, 0.0, 1 },     -- Black
}

-- Glow (player frame only; the artwork is in the Portrait* and BarBackground*Glow* files). Two independent levels:
--   Glow1 = IN COMBAT (red).   Glow2 = THREAT (status 1..3, coloured by GetThreatStatusColor).
-- Each fades in and out on its own, every transition taking `fade` seconds. See Logic.GlowState / ns.UpdateGlow.
local GLOW = {
    fade   = 0.15,
    color  = { 1.00, 0.00, 0.00 },         -- Glow1 (combat); also the starting colour of Glow2
    units  = { player = true },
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

-- Faction emblems drawn ON TOP of the coloured pip disc.
local PVP_ICONS = {
    Horde    = "Interface\\TargetingFrame\\UI-PVP-Horde",
    Alliance = "Interface\\TargetingFrame\\UI-PVP-Alliance",
    FFA      = "Interface\\TargetingFrame\\UI-PVP-FFA",
}
local PVP_TC = { 0, 0.609375, 0, 0.640625 }

-- Status badge ("pip") artwork: see PIP below (round pips) and LEVELPIP (the level pip).


-- Background colour (r, g, b, a) of every badge except PvP (which is faction-coloured).
local BADGE_BG = { 0, 0, 0, 1 }     -- fully opaque so nothing shows through a badge

-- Look of the custom nameplates (Frames/UnitPlate.lua: the Target and Target of Target plates), in pixels, before the
-- per-layout scale.
-- Layout: [portrait + small level pip under it] [health bar], power bar under the health bar, name under the
-- bars, debuff row above the health bar, buff row under the name (both rows start at the left, grow right).
local PLATE = {
    -- Z ORDER (2.19.0). All plates sit on the BACKGROUND strata: below the map, action bars, chat (LOW), tooltips and
    -- every other UI frame. Inside that strata an explicit frame level decides who is on top, so it no longer depends
    -- on which plate happened to be built last: generic plates < Target of Target plate < Target plate.
    strata        = "BACKGROUND",
    levelGeneric  = 10,     -- the minimal plates (Frames/OtherPlates.lua)
    levelTot      = 90,     -- the Target of Target plate
    levelTarget   = 100,    -- the Target plate: always above the generic ones (its children use root level + 1..8)
    -- SOLID (2.20.1): the Target and Target of Target plates are fully opaque: no translucent black behind the bars,
    -- the cast bar or the aura icons, so the generic plates behind never show through. 1 = solid.
    solidAlpha    = 1,
    portraitSize = 33, -- portrait diameter (2.12.0: 22; +50% in 2.12.1)
    pipSize  = 12.8,  -- height of the level pip (a 2:1 rectangle) docked under the portrait; the elite pip's outer diameter
    barW     = 110,   -- about a standard nameplate
    barH     = 12,
    powerH   = 5,
    -- VERTICAL SPACING (2.21.6, condensed). Each bar reserves BAR.padY (5 px) above and below its fill for the border
    -- artwork, much of it transparent. The values below may be NEGATIVE to overlap that reserved space.
    -- Lower = tighter. The result on screen (before the plate's scale) is given in each comment.
    gap      = -8,    -- health bar to power bar. Fill to fill = gap + 10, so -7 = 3 px
    levelFont = 8,
    nameFont  = 10,   -- the name sits under the bars
    nameGap   = -3,   -- power bar to the name row. Power fill to name row = nameGap + 5, so -3 = 2 px
    auraSize = 18,    -- aura icon size (timer / stack text are 40% of it)
    auraGap  = 1,     -- space between the OUTER edges of the health bar and the aura row above it
    auraTimerFont  = 10,   -- timer number drawn ON the icon (white, no "s")
    auraTimerLimit = 15,   -- ...and only when this many seconds or fewer remain
    auraMax  = 6,     -- icons per row (debuffs, buffs)
    auraLift = -3,    -- debuff row above the health bar. Fill to icons = auraLift + 5, so -3 = 2 px
    buffGap  = 0,     -- space between the name row and the buff row under it
}

-- Minimal plate for every OTHER unit (Frames/OtherPlates.lua): name (left) + small level pip (right), a thin health bar
-- underneath. Name font, pip size and level font come from PLATE so all plates match.
local MINI = {
    width  = 110,    -- the same as a standard nameplate / the big plates' bar width
    nameH  = 12,     -- height of the name row (the text itself starts textTop below its top)
    textTop = 2,     -- distance from the top of the name row to the top of the letters: the level pip's top is level with this
    barH   = 4,      -- the narrow health bar; its BOTTOM edge is level with the bottom of the level pip
    fadeIn     = 1,    -- seconds: a plate that appears starts fully transparent and fades in to the engine plate's alpha
    settleTime = 2,    -- seconds a NEW plate's source alpha is re-read at settleStep intervals (the engine ramps a new
    settleStep = 0.02, --   plate's alpha without telling us); afterwards the SetAlpha hooks and the 1s sweep take over
    -- opacity by distance (CheckInteractDistance steps; see API.Unit.RangeBand): within the near step = full, within the
    -- mid step = half, beyond = faint. Steps on this client: 3 = ~10 yd (duel), 1 = ~28 yd (inspect).
    rangeNear  = 3,
    rangeMid   = 1,
    bandAlpha  = { near = 1, mid = 0.5, far = 0.25 },
    pipGap = 3,      -- space between the name and the pip (the health bar ends where the name ends, i.e. before the pip)
}

-- Elite pips (2.18.0): a badge like the level pip (black disc + border) with the elite artwork inside.
-- Where the artwork comes from, in order:
--   file  = a texture in this addon's Textures folder (name without extension, e.g. "EliteGold"); nil = not supplied yet
--   atlas = a Blizzard atlas, used when the client has it (checked with C_Texture.GetAtlasInfo)
--   dummy = no artwork at all: the badge's disc is tinted this colour instead (a plain gold / silver dot)
-- iconScale = the artwork's size as a fraction of the badge's visible disc.
local ELITE = {
    gold   = { file = nil, atlas = "nameplates-icon-elite-gold",   dummy = { 1.00, 0.82, 0.00 } },
    silver = { file = nil, atlas = "nameplates-icon-elite-silver", dummy = { 0.78, 0.80, 0.85 } },
    iconScale  = 1.15,
    frameBadge = 0.6,   -- Target FRAME: badge size as a fraction of the frame's badge canvas (the level badge uses 0.6)
    miniGap    = 2,     -- other plates: space between the level pip and the elite pip to its right
}

-- Cast bars (Frames/CastBar.lua) under the Target frame and the Target nameplate. Spell name is always white.
local CAST = {
    castColor    = { 1, 0.7, 0 },       -- normal cast: gold
    channelColor = { 0.3, 0.8, 0.3 },   -- channel: green (drains instead of filling)
    -- Target FRAME: under the health bar, below the name (when the name is shown), as long as the health bar
    frameH     = 12,
    frameFont  = 11,
    frameGap   = 3,     -- space between the health bar's border and the cast bar's border
    frameNameH = 14,    -- room taken by the name under the health bar (name font 12 + a little)
    -- Target NAMEPLATE: as wide as the plate's bars, under the buff row (or under the name when there are no buffs)
    plateH    = 10,
    plateFont = 9,
    plateGap  = -3,     -- buff row / name row to the cast bar. To the cast FILL = plateGap + 5, so -3 = 2 px (2.21.6)
}

------------------------------------------------------------------------------
-- 2.21.0 ARTWORK (folder Textures2). Constants only; the code that uses them is added step by step.
-- The tables below describe the Textures2 artwork; ART and GLOW above hold the look settings that are not artwork.
------------------------------------------------------------------------------

-- Every file of the set (names without .tga). /cr textures shows them all.
local FILES = {
    portrait = { "PortraitRing", "PortraitMask", "PortraitBackground", "PortraitGlow1", "PortraitGlow2" },   -- 128x128
    levelPip = { "LevelPipBorder", "LevelPipBackground" },                                                   -- 32x16
    bar      = { "Bar", "BarBackground1", "BarBackground1Glow1", "BarBackground1Glow2",
                 "BarBackground2", "BarBackground2Glow1", "BarBackground2Glow2", "BarBorder1", "BarBorder2" },  -- 256x32
}

-- PortraitAssembly.txt. All coordinates are in texels of the 128x128 canvas, origin top-left, y DOWN.
-- Everything below is a margin measured from the canvas edge. The ring is 4 px wide.
local PORTRAIT = {
    canvas = 128,
    ring = "PortraitRing", 
    mask = "PortraitMask", 
    background = "PortraitBackground",
    glow1 = "PortraitGlow1", 
    glow2 = "PortraitGlow2",
    ringInset = 8,
    ringWidth = 4,            -- the ring's OUTER edge is 8 px in: visible ring diameter = 128 - 16 = 112
    backgroundInset = 10,
    maskInset = 11,
    glow1Inset = 4,
    glow2Inset = 0,
    ringDiameter = 112,                      -- canvas - 2 * ringInset: portraitSize means THIS diameter (2.21.0)
    -- bars sit this far from the canvas edge (measured at full size, 128 px; scaled with the portrait, never below minGap)
    gap = -8,
    minGap = -8,
    -- connection points (pips dock here by their OPPOSITE point)
    points = {
        W  = { 10, 64 },  NW = { 26, 26 },  N  = { 64, 10 },  NE = { 102, 26 },
        E  = { 118, 64 }, SE = { 102, 102 }, S = { 64, 118 }, SW = { 26, 102 }, C = { 64, 64 },
    },
    backgroundColor = { 0, 0, 0, 1 },        -- the artwork is white: tinted black, fully opaque
    opposite = { W = "E", E = "W", N = "S", S = "N", NW = "SE", SE = "NW", NE = "SW", SW = "NE", C = "C" },
    -- East and West are taken by the bars; these are the slots the status pips use
    slots = { pvp = "NE", combat = "NW", leader = "SW", resting = "SE", happiness = "SE", marker = "N", level = "S" },
}

-- LevelPip.txt: a 32x16 rectangle (border + solid background), level text in the 18x12 text area
-- (inset 7 px left / right, 2 px top / bottom). Its height is the old round level pip's size; width = 2 x height.
local LEVELPIP = {
    border = "LevelPipBorder", background = "LevelPipBackground",
    w = 32, h = 16, textW = 18, textH = 12, insetX = 7, insetY = 2,
    borderColor = ART.borderColor,           -- gold, as before
}

-- BarAssembly.txt: every bar image is 256x32 and is drawn as a 9-slice. The fill (Bar) is the size of the MIDDLE CENTRE
-- slice, so barLength / barHeight are the fill; border, background and glow extend 9 px left / right and 5 px top / bottom.
local BAR = {
    texW = 256,
    texH = 32,
    left = 9,
    right = 9,
    top = 5,
    bottom = 5,
    xs = { 0, 9, 247, 256 },                 -- column edges: left | centre | right
    ys = { 0, 5, 27, 32 },                   -- row edges:    top  | middle | bottom
    fill = "Bar",
    -- Border1 = main bars (unit frames, target cast bars); Border2 = nameplate health / power bars (no end caps)
    sets = {
        [1] = { background = "BarBackground1", glow1 = "BarBackground1Glow1", glow2 = "BarBackground1Glow2", border = "BarBorder1" },
        [2] = { background = "BarBackground2", glow1 = "BarBackground2Glow1", glow2 = "BarBackground2Glow2", border = "BarBorder2" },
    },
}
BAR.padX, BAR.padY = BAR.left, BAR.top       -- outer frame = fill + 2 x pad (18 px wider, 10 px taller)
-- Bar.tga has transparent space where the border / glow go: the fill uses only its middle-centre slice
BAR.crop = { BAR.left / BAR.texW, 1 - BAR.right / BAR.texW, BAR.top / BAR.texH, 1 - BAR.bottom / BAR.texH }
BAR.borderColor = ART.borderColor            -- the artwork is white: tinted gold like the pips' borders (one constant to change)
BAR.backgroundColor = { 0.1, 0.1, 0.1, 1 }         -- the artwork is white: tinted black, fully opaque

-- Round pips (PvP, combat, leader, pet happiness, elite): the portrait's own background + ring artwork, scaled down.
-- 2.21.1: the background + ring are sized FROM THE ICON: ring outer diameter = icon size x ringOverIcon, so changing
--   iconRatio (or an icon's own scale) enlarges the border and background with it.
--   iconRatio    = an icon at scale 1, as a fraction of B (the frame's badge size). Raise it to enlarge the pip artwork.
--   ringOverIcon = ring OUTER diameter / icon size. 1.0 = the ring's outer edge touches the icon's box; 1.1 = a slightly
--                  larger background + border around the icon. THIS is the number to change for a bigger / smaller border.
--   ringRatio    = the artwork's own geometry (ring outer diameter / canvas = 112 / 128). NOT a size setting: a LARGER
--                  value makes the pip SMALLER (the canvas is the ring diameter divided by it). Leave it derived.
local PIP = {
    bg = PORTRAIT.background,
    border = PORTRAIT.ring,
    borderColor = ART.borderColor,
    ringRatio = PORTRAIT.ringDiameter / PORTRAIT.canvas,
    iconRatio = 1.0,
    ringOverIcon = 1.0,
    showBackground = false, -- show the background and border behind the pip.
}

-- Floating combat text beside the two big nameplates (Frames/CombatText.lua). Pixels are screen (UIParent) pixels: the
-- numbers do NOT follow the plate's scale.
local FCT = {
    size      = 14,
    critSize  = 20,
    rise      = 36,      -- how far a number floats up
    duration  = 1.1,     -- seconds on screen
    fadeDelay = 0.35,    -- seconds at full opacity before fading
    poolSize  = 24,      -- numbers that can be on screen at once (then the oldest is reused)
    frameLevel = 120,    -- above the plates, still in the BACKGROUND strata
    -- side of the plate the numbers appear on, and the offset from that side's middle (x positive = right, y = up).
    -- The ToT plate uses its LEFT side: the Target plate is on its right.
    anchor = {
        target       = { side = "RIGHT", x = 6,  y = 0 },
        targettarget = { side = "LEFT",  x = -6, y = 0 },
    },
    -- successive hits cycle through these: { distance further from the plate, up }
    stagger = { { 0, 0 }, { 22, 10 }, { 6, -10 }, { 28, -2 } },
    colors = {
        damage = { 1.00, 0.90, 0.30 },     -- school unknown / secret
        heal   = { 0.20, 1.00, 0.20 },
        miss   = { 0.80, 0.80, 0.80 },
    },
    schools = {                            -- damage colour by schoolMask
        [1]  = { 1.00, 1.00, 1.00 },       -- physical
        [2]  = { 1.00, 0.90, 0.50 },       -- holy
        [4]  = { 1.00, 0.50, 0.00 },       -- fire
        [8]  = { 0.70, 1.00, 0.40 },       -- nature
        [16] = { 0.50, 0.90, 1.00 },       -- frost
        [32] = { 0.65, 0.50, 1.00 },       -- shadow
        [64] = { 1.00, 0.50, 1.00 },       -- arcane
    },
}

S.FCT        = FCT
S.FILES      = FILES
S.PORTRAIT   = PORTRAIT
S.LEVELPIP   = LEVELPIP
S.BAR        = BAR
S.PLATE      = PLATE
S.CAST       = CAST
S.ELITE      = ELITE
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
