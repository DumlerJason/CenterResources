local ADDON, ns = ...

-- Small building blocks shared by every frame: bars, text, badges, tooltip anchor, saved position.
-- Plain widget code only: no game-data reads (those are in API/ and Logic/).
local W = {}
ns.Widgets = W

------------------------------------------------------------
-- Helpers (secret-value safe: values go straight into
-- StatusBar / FontString APIs, no arithmetic on them)
------------------------------------------------------------
function W.SetBarValue(bar, cur, max)
    bar:SetMinMaxValues(0, max)
    if Enum and Enum.StatusBarInterpolation then
        bar:SetValue(cur, Enum.StatusBarInterpolation.ExponentialEaseOut)
    else
        bar:SetValue(cur)
    end
end

local function SetBarTextNow(fs, cur, max)
    fs:SetText(string.format("%s/%s", ns.API.Abbreviate(cur), ns.API.Abbreviate(max)))
end

function W.SetBarText(fs, cur, max)
    if not pcall(SetBarTextNow, fs, cur, max) then fs:SetText("") end
end

function W.MakeText(parent, size)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    local font = fs:GetFont()
    fs:SetFont(font, size or 12, "OUTLINE")
    fs:SetTextColor(1, 1, 1)
    return fs
end

------------------------------------------------------------
-- 9-slice (BarAssembly.txt): one 256x32 texture drawn as 9 textures. The CENTRE slice is exactly the rectangle it is
-- placed around (the bar's fill); the corners are fixed size and sit outside it, the edges stretch along its sides.
------------------------------------------------------------
local SLICE_ROWS = { "T", "M", "B" }
function W.NineSlice(parent, layer, sublevel, path)
    local B = ns.Style.BAR
    local n = { parts = {} }
    for row = 1, 3 do
        for col = 1, 3 do
            local t = parent:CreateTexture(nil, layer, nil, sublevel)
            t:SetTexture(path)
            t:SetTexCoord(B.xs[col] / B.texW, B.xs[col + 1] / B.texW, B.ys[row] / B.texH, B.ys[row + 1] / B.texH)
            n.parts[SLICE_ROWS[row] .. col] = t
        end
    end
    return n
end

-- Place the slices around `rect` (a frame or texture): the centre covers rect, the border pads (px, py) lie outside it.
function W.PlaceNineSlice(n, rect, px, py)
    local p = n.parts
    local function Pt(t, point, relPoint) t:ClearAllPoints(); t:SetPoint(point, rect, relPoint, 0, 0) end
    p.T1:SetSize(px, py); Pt(p.T1, "BOTTOMRIGHT", "TOPLEFT")
    p.T3:SetSize(px, py); Pt(p.T3, "BOTTOMLEFT", "TOPRIGHT")
    p.B1:SetSize(px, py); Pt(p.B1, "TOPRIGHT", "BOTTOMLEFT")
    p.B3:SetSize(px, py); Pt(p.B3, "TOPLEFT", "BOTTOMRIGHT")
    p.T2:SetHeight(py); p.T2:ClearAllPoints()
    p.T2:SetPoint("BOTTOMLEFT", rect, "TOPLEFT", 0, 0); p.T2:SetPoint("BOTTOMRIGHT", rect, "TOPRIGHT", 0, 0)
    p.B2:SetHeight(py); p.B2:ClearAllPoints()
    p.B2:SetPoint("TOPLEFT", rect, "BOTTOMLEFT", 0, 0); p.B2:SetPoint("TOPRIGHT", rect, "BOTTOMRIGHT", 0, 0)
    p.M1:SetWidth(px); p.M1:ClearAllPoints()
    p.M1:SetPoint("TOPRIGHT", rect, "TOPLEFT", 0, 0); p.M1:SetPoint("BOTTOMRIGHT", rect, "BOTTOMLEFT", 0, 0)
    p.M3:SetWidth(px); p.M3:ClearAllPoints()
    p.M3:SetPoint("TOPLEFT", rect, "TOPRIGHT", 0, 0); p.M3:SetPoint("BOTTOMLEFT", rect, "BOTTOMRIGHT", 0, 0)
    p.M2:ClearAllPoints()
    p.M2:SetPoint("TOPLEFT", rect, "TOPLEFT", 0, 0); p.M2:SetPoint("BOTTOMRIGHT", rect, "BOTTOMRIGHT", 0, 0)
end

function W.NineSliceColor(n, r, g, b, a)
    for _, t in pairs(n.parts) do t:SetVertexColor(r, g, b, a or 1) end
end

-- Glow textures: visibility is Show / Hide, and the fade is the alpha of the COLOUR call. (SetAlpha plus a separate
-- SetVertexColor is unreliable: the colour call carries its own alpha and can undo the fade.)
function W.SetGlowTexture(t, r, g, b, a)
    if a > 0 then t:SetVertexColor(r, g, b, a); t:Show() else t:Hide() end
end

function W.SetGlowSlices(n, r, g, b, a)
    for _, t in pairs(n.parts) do W.SetGlowTexture(t, r, g, b, a) end
end

function W.NineSliceShown(n, shown)
    for _, t in pairs(n.parts) do t:SetShown(shown) end
end

------------------------------------------------------------
-- Bars
------------------------------------------------------------
local BAR_TEX = ns.TEX .. ns.Style.BAR.fill     -- built once (the old code joined the two strings on every call)
function W.BarPath()
    return (ns.DB and ns.DB.general.barStyle == "flat") and ns.FLAT or BAR_TEX
end

-- Set a bar's fill. The StatusBar's own texture is ALWAYS a plain flat one: the engine decides how much of it shows, which is
-- exact and works with secret values. The "smooth" style (Bar.tga) is an extra texture drawn on top of the filled part:
-- anchored to the status bar's fill region, so it follows the fill (reverse fill, cast bar timers...), and cropped to the
-- middle-centre slice of the file (the rest of Bar.tga is the transparent border / glow area). It is stretched over the
-- fill, not cropped by value, and tinted like the fill (see the SetStatusBarColor hook). Nothing here depends on how the
-- engine treats a status bar texture's texture coordinates.
function W.SetBarTexture(bar, path)
    bar:SetStatusBarTexture(ns.FLAT)
    local art = bar.fillArt
    if path ~= BAR_TEX then
        if art then art:Hide() end
        return
    end
    if not art then
        art = bar:CreateTexture(nil, "ARTWORK", nil, 1)
        art:SetTexture(BAR_TEX)
        local c = ns.Style.BAR.crop
        art:SetTexCoord(c[1], c[2], c[3], c[4])
        bar.fillArt = art
        hooksecurefunc(bar, "SetStatusBarColor", function(self, r, g, b, a)    -- the art takes the fill's colour
            self.fillArt:SetVertexColor(r, g, b, a or 1)
        end)
    end
    local fill = bar:GetStatusBarTexture()
    if fill then art:SetAllPoints(fill) end
    local r, g, b, a = bar:GetStatusBarColor()                -- the colour the fill already has
    if r then art:SetVertexColor(r, g, b, a or 1) end
    art:Show()
end

-- Frame level of a bar. Its border frame sits one level above, so set a bar's level with THIS, not bar:SetFrameLevel.
function W.SetBarLevel(bar, level)
    bar:SetFrameLevel(level)
    if bar.borderFrame then bar.borderFrame:SetFrameLevel(level + 1) end
end

-- A bar. The StatusBar IS the fill rectangle: size, anchor and fill it exactly as before. `border` = 1 or 2 adds the
-- BarAssembly artwork around it (background below the fill, border above it, both extending bar.padX / bar.padY outside
-- the fill: 9 px at the sides, 5 px top and bottom): 1 = main bars (end caps), 2 = nameplate bars (simplified).
-- nil = no border: a plain solid black rectangle 1 px larger than the fill (the minimal plates).
-- All backgrounds are fully opaque.
function W.MakeBar(parent, border)
    local B = ns.Style.BAR
    local bar = CreateFrame("StatusBar", nil, parent)
    W.SetBarTexture(bar, ns.FLAT)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    if border then
        local files = B.sets[border]
        bar.border = border
        bar.padX, bar.padY = B.padX, B.padY
        bar.bgSlices = W.NineSlice(bar, "BACKGROUND", 0, ns.TEX .. files.background)
        W.PlaceNineSlice(bar.bgSlices, bar, B.padX, B.padY)
        W.NineSliceColor(bar.bgSlices, unpack(B.backgroundColor))
        bar.borderFrame = CreateFrame("Frame", nil, bar)           -- above the fill and the text
        bar.borderFrame:SetAllPoints(bar)
        bar.borderFrame:SetFrameLevel(bar:GetFrameLevel() + 1)
        bar.borderSlices = W.NineSlice(bar.borderFrame, "ARTWORK", 0, ns.TEX .. files.border)
        W.PlaceNineSlice(bar.borderSlices, bar, B.padX, B.padY)
        W.NineSliceColor(bar.borderSlices, unpack(B.borderColor))
    else
        bar.padX, bar.padY = 0, 0
        local bg = bar:CreateTexture(nil, "BACKGROUND")
        bg:SetPoint("TOPLEFT", -1, 1)
        bg:SetPoint("BOTTOMRIGHT", 1, -1)
        bg:SetColorTexture(0, 0, 0, 1)
        bar.flatBg = bg
    end
    bar.text = W.MakeText(bar, 11)
    bar.text:SetPoint("CENTER")
    return bar
end

-- The portrait's layers on frame `pf`: background (opaque), the unit's portrait cut to a circle by the mask, the ring.
-- All three artwork files share one 128-style canvas, so they only need centring and the same scale. The class / reaction
-- tint goes on parts.ring (Info.lua); showRing hides it.
function W.MakePortrait(pf)
    local P = ns.Style.PORTRAIT
    local parts = {}
    parts.bg = pf:CreateTexture(nil, "BACKGROUND", nil, -6)
    parts.bg:SetTexture(ns.TEX .. P.background)
    parts.bg:SetVertexColor(unpack(P.backgroundColor))
    parts.portrait = pf:CreateTexture(nil, "ARTWORK")
    parts.mask = pf:CreateMaskTexture()
    parts.mask:SetTexture(ns.TEX .. P.mask, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    parts.portrait:AddMaskTexture(parts.mask)
    parts.ring = pf:CreateTexture(nil, "OVERLAY", nil, 1)
    parts.ring:SetTexture(ns.TEX .. P.ring)
    return parts
end

-- Size and centre the layers for a ring of outer diameter D. The mask file is drawn at canvas size; the portrait image
-- only has to cover the mask's circle (canvas minus the mask's own 11 px margin on each side).
function W.LayoutPortrait(parts, pf, D)
    local P = ns.Style.PORTRAIT
    local canvas = W.PortraitMetrics(D)
    local inner = canvas * (P.canvas - 2 * P.maskInset) / P.canvas
    local function Fit(t, size)
        t:ClearAllPoints()
        t:SetPoint("CENTER", pf, "CENTER", 0, 0)
        t:SetSize(size, size)
    end
    Fit(parts.bg, canvas); Fit(parts.mask, canvas); Fit(parts.ring, canvas)
    Fit(parts.portrait, inner)
    if parts.glow1 then Fit(parts.glow1, canvas); Fit(parts.glow2, canvas) end
    return canvas
end

-- GLOW layers (the player frame): level 1 = combat, level 2 = threat. White artwork, tinted by the glow state machine
-- (Frames/Glow.lua), fully transparent until a level fades in. They sit BEHIND the portrait's background.
function W.AddPortraitGlow(parts, pf)
    local P = ns.Style.PORTRAIT
    parts.glow2 = pf:CreateTexture(nil, "BACKGROUND", nil, -8)
    parts.glow2:SetTexture(ns.TEX .. P.glow2)
    parts.glow1 = pf:CreateTexture(nil, "BACKGROUND", nil, -7)
    parts.glow1:SetTexture(ns.TEX .. P.glow1)
    parts.glow1:Hide(); parts.glow2:Hide()                  -- hidden until Frames/Glow.lua fades a level in
end

-- The same two levels around a bordered bar: 9-slices of BarBackgroundNGlow1 / Glow2 drawn UNDER the opaque black
-- background (so whatever the glow files hold in their middle is covered; only the glow around the bar shows).
function W.AddBarGlow(bar)
    local B = ns.Style.BAR
    local files = B.sets[bar.border]
    bar.glow2Slices = W.NineSlice(bar, "BACKGROUND", -2, ns.TEX .. files.glow2)
    bar.glow1Slices = W.NineSlice(bar, "BACKGROUND", -1, ns.TEX .. files.glow1)
    for _, n in ipairs({ bar.glow1Slices, bar.glow2Slices }) do
        W.PlaceNineSlice(n, bar, B.padX, B.padY)
        W.NineSliceShown(n, false)                          -- hidden until Frames/Glow.lua fades a level in
    end
end

-- Portrait artwork metrics for a portrait whose RING has outer diameter D (what portraitSize means):
--   canvas = size of the 128x128 artwork that puts the ring at D;  gap = the 4 px bar gap at that scale (at least 1 px);
--   margin = how far the canvas sticks out beyond D on each side.
-- The bars' outer (border) edge sits `gap` outside the canvas edge.
function W.PortraitMetrics(D)
    local P = ns.Style.PORTRAIT
    local canvas = D * P.canvas / P.ringDiameter
    local gap = math.max(P.minGap, P.gap * canvas / P.canvas)
    return canvas, gap, (canvas - D) / 2
end

-- A round badge: opaque disc (PortraitBackground) + gold ring (PortraitRing): the portrait artwork scaled down. Both start
-- hidden; size/position them yourself (both textures share the same canvas size, see W.RoundPipCanvas / W.DockRound) and
-- show them with W.ShowBadge. `col` = disc colour.
-- Used by the unit frames' status pips (PvP, combat, leader, happiness), the elite pip, ...
function W.MakeBadgeBG(parent, col)
    local PIP = ns.Style.PIP
    local BADGE_BG = ns.Style.BADGE_BG
    local c = col or BADGE_BG
    local b = col or PIP.borderColor
    local t = parent:CreateTexture(nil, "OVERLAY", nil, 0)
    local a = 0
    if PIP.showBackground then a = 1 end
    t:SetTexture(ns.TEX .. PIP.bg)
    t:SetVertexColor(c[1], c[2], c[3], 1)
    t:SetAlpha(a)
    t:Hide()
    t.border = parent:CreateTexture(nil, "OVERLAY", nil, 4)
    t.border:SetTexture(ns.TEX .. PIP.border)
    t.border:SetVertexColor(unpack(PIP.borderColor))
    t.border:SetAlpha(a)
    t.border:Hide()
    return t
end

-- Canvas size (both textures of a round pip) that puts the ring's OUTER diameter at `diameter`.
function W.RoundPipCanvas(diameter)
    return diameter / ns.Style.PIP.ringRatio
end

-- Canvas size for a round pip that has an icon of `iconSize` on it (2.21.1): the ring's outer diameter is
-- iconSize x PIP.ringOverIcon, so the background + border are always a little larger than the icon.
function W.RoundPipCanvasFor(iconSize)
    return W.RoundPipCanvas(iconSize * ns.Style.PIP.ringOverIcon)
end

-- The elite pip's canvas for a pip of nominal size `base` (the old 2.20 pip size): its icon is base x iconRatio x iconScale.
function W.ElitePipCanvas(base)
    local PIP, E = ns.Style.PIP, ns.Style.ELITE
    return W.RoundPipCanvasFor(base * PIP.iconRatio * E.iconScale)
end

-- The LEVEL pip: a 2:1 rectangle (LevelPipBackground + LevelPipBorder), same interface as a round badge (ShowBadge,
-- .border). The level text is centred on it by the caller. Size it with W.SizeLevelPip, place it with W.DockLevelPip.
function W.MakeLevelPip(parent, col)
    local L, BADGE_BG = ns.Style.LEVELPIP, ns.Style.BADGE_BG
    local c = col or BADGE_BG
    local t = parent:CreateTexture(nil, "OVERLAY", nil, 0)
    t:SetTexture(ns.TEX .. L.background)
    t:SetVertexColor(c[1], c[2], c[3], 1)   -- always opaque
    t:Hide()
    t.border = parent:CreateTexture(nil, "OVERLAY", nil, 4)
    t.border:SetTexture(ns.TEX .. L.border)
    t.border:SetVertexColor(unpack(L.borderColor))
    t.border:Hide()
    return t
end

-- h = the pip's height; the width follows the artwork (32:16)
function W.SizeLevelPip(t, h)
    local L = ns.Style.LEVELPIP
    local w = h * L.w / L.h
    t:SetSize(w, h)
    t.border:SetSize(w, h)
    return w
end

------------------------------------------------------------
-- Docking on the portrait (PortraitAssembly.txt). The portrait artwork has 8 connection points; a pip is placed so that
-- its OPPOSITE point sits on the portrait's point (a pip docked at the portrait's north uses its own south), so nothing
-- overlaps the portrait.
------------------------------------------------------------
-- Offset (x right, y up) of one of the portrait's connection points from the portrait's centre, for a canvas of that size.
function W.DockPoint(slot, portraitCanvas)
    local P = ns.Style.PORTRAIT
    local p, c = P.points[slot], P.points.C
    local k = portraitCanvas / P.canvas
    return (p[1] - c[1]) * k, -(p[2] - c[2]) * k
end

-- Centre offset for a ROUND pip (its own 128-style canvas, its own connection points) docked on `slot`.
function W.DockRound(slot, portraitCanvas, pipCanvas)
    local P = ns.Style.PORTRAIT
    local px, py = W.DockPoint(slot, portraitCanvas)
    local qx, qy = W.DockPoint(P.opposite[slot], pipCanvas)
    return px - qx, py - qy
end

-- Anchor names for compass points
local ANCHOR = { N = "TOP", S = "BOTTOM", E = "RIGHT", W = "LEFT", NE = "TOPRIGHT", NW = "TOPLEFT", SE = "BOTTOMRIGHT", SW = "BOTTOMLEFT" }

-- A rectangular object (texture, text): its own opposite edge / corner is anchored to the portrait's point, `rel` being a
-- frame centred on the portrait. Works for text of any width, nothing to measure.
function W.DockRect(obj, rel, slot, portraitCanvas)
    local x, y = W.DockPoint(slot, portraitCanvas)
    obj:ClearAllPoints()
    obj:SetPoint(ANCHOR[ns.Style.PORTRAIT.opposite[slot]], rel, "CENTER", x, y)
end

function W.DockLevelPip(t, rel, slot, portraitCanvas)
    W.DockRect(t, rel, slot, portraitCanvas)
    W.DockRect(t.border, rel, slot, portraitCanvas)
end

-- ELITE PIP (2.18.0): a badge (W.MakeBadgeBG: black disc + border) with the elite artwork on top (bg.icon).
-- Size / place it with W.PlaceElitePip, show it with W.SetElitePip(bg, "gold" | "silver" | nil).
function W.MakeElitePip(parent)
    local bg = W.MakeBadgeBG(parent)
    bg.icon = parent:CreateTexture(nil, "OVERLAY", nil, 2)       -- between the disc (0) and the border (4)
    bg.icon:Hide()
    return bg
end

-- canvas = the badge's artwork canvas size (W.ElitePipCanvas); point / rel / relPoint / x / y = where its centre goes.
function W.PlaceElitePip(bg, canvas, rel, relPoint, x, y)
    local PIP = ns.Style.PIP
    local icon = canvas * PIP.ringRatio / PIP.ringOverIcon                 -- = base x iconRatio x iconScale (see W.ElitePipCanvas)
    for _, t in ipairs({ bg, bg.border, bg.icon }) do
        t:ClearAllPoints()
        t:SetPoint("CENTER", rel, relPoint, x or 0, y or 0)
    end
    bg:SetSize(canvas, canvas); bg.border:SetSize(canvas, canvas)
    bg.icon:SetSize(icon, icon)
end

-- Where the artwork for a kind comes from: "file" | "atlas" | "dummy" (decided once per kind).
local eliteSource = {}
function W.EliteSource(kind)
    local E = ns.Style.ELITE[kind]
    if not E then return nil end
    if not eliteSource[kind] then
        eliteSource[kind] = (E.file and "file") or (ns.API.AtlasExists(E.atlas) and "atlas") or "dummy"
    end
    return eliteSource[kind]
end

function W.ResetEliteSource() eliteSource = {} end    -- (tests / diagnostics)

function W.SetElitePip(bg, kind)
    if not kind then
        W.ShowBadge(bg, false)
        bg.icon:Hide()
        bg.kind = nil
        return
    end
    if bg.kind ~= kind then              -- only touch the textures when the kind changes
        bg.kind = kind
        local E, src = ns.Style.ELITE[kind], W.EliteSource(kind)
        local c = ns.Style.BADGE_BG
        if src == "file" then
            bg.icon:SetTexture(ns.TEX .. E.file)
        elseif src == "atlas" then
            bg.icon:SetAtlas(E.atlas)
        else                             -- dummy: tint the disc, no artwork
            c = E.dummy
        end
        bg:SetVertexColor(c[1], c[2], c[3], 1)
        bg.icon:SetShown(src ~= "dummy")
    end
    W.ShowBadge(bg, true)
end

-- Show/hide a badge's background and its border together.
function W.ShowBadge(bg, shown)
    bg:SetShown(shown)
    if bg.border then bg.border:SetShown(shown) end
end

------------------------------------------------------------
-- Position save / restore (scale-independent offsets from screen center)
------------------------------------------------------------
function W.SavePosition(b)
    local root = b.root
    local s = root:GetScale()
    local cx, cy = root:GetCenter()
    local ux, uy = UIParent:GetCenter()
    local pos = ns.GetPos(b.unit)
    if cx and ux then
        pos.x = math.floor(cx * s - ux + 0.5)
        pos.y = math.floor(cy * s - uy + 0.5)
    end
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "CENTER", pos.x / s, pos.y / s)
end

-- Return the block for the unit name.
function ns.GetUnitFrame(unit)
    return ns.blocks[unit]
end

-- Every tooltip (the unit frame's own and the aura tooltips) goes to the same spot.
function ns.AnchorTooltip(b)
    GameTooltip:SetOwner(b.root, "ANCHOR_RIGHT")
end
