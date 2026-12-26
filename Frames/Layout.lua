local ADDON, ns = ...

-- Sizes and positions everything inside a block. Out of combat only (protected frames).
local API = ns.API
local S = ns.Style
local PREDICT, PIP = S.PREDICT, S.PIP
local W = ns.Widgets

------------------------------------------------------------
-- Layout (out of combat only; protected frames)
------------------------------------------------------------
function ns.LayoutPips(b, n, powerType)
    local size = ns.DB.general.secondarySize
    local gap = 3
    b.sec:SetSize(math.max(1, n * size + (n - 1) * gap), size)
    local c = API.Power.BarColorFor(powerType) or { r = 1, g = 0.9, b = 0.2 }
    for i = 1, 10 do
        local pip = b.pips[i]
        if i <= n then
            if not pip then
                pip = CreateFrame("StatusBar", nil, b.sec)
                pip:SetStatusBarTexture(ns.FLAT)
                local bg = pip:CreateTexture(nil, "BACKGROUND")
                bg:SetPoint("TOPLEFT", -1, 1)
                bg:SetPoint("BOTTOMRIGHT", 1, -1)
                bg:SetColorTexture(0, 0, 0, 0.65)
                pip:SetMinMaxValues(i - 1, i)
                b.pips[i] = pip
            end
            pip:SetSize(size, size)
            pip:ClearAllPoints()
            pip:SetPoint("TOPLEFT", b.sec, "TOPLEFT", (i - 1) * (size + gap), 0)
            pip:SetStatusBarColor(c.r, c.g, c.b)
            pip:Show()
        elseif pip then
            pip:Hide()
        end
    end
    b.secN, b.secSize, b.secType = n, size, powerType
end

-- How far a frame's bars reach beyond the root's left / right edge (the root is the portrait ring's square): the
-- portrait artwork's margin, the gap, then the bar with its 9 px borders.
function ns.BarReach(c)
    local _, gap, margin = W.PortraitMetrics(c.portraitSize)
    local pad = S.BAR.padX
    return margin + gap + pad + c.barLength + pad
end

function ns.ApplyLock(b)
    local c = ns.Cfg(b.unit)
    local g = ns.DB.general
    local root = b.root
    local L = ns.BarReach(c)

    b.overlay:SetShown(not g.locked and c.enabled)
    if g.locked then
        root:SetHitRectInsets(0, 0, 0, 0)
    else
        root:SetHitRectInsets(-L, -L, -10, -30)
    end

    if b.unit == "player" then
        root:SetShown(c.enabled)
    elseif c.enabled and g.locked then
        RegisterUnitWatch(root)          -- show/hide with the unit, even in combat
    else
        UnregisterUnitWatch(root)
        root:SetShown(c.enabled and not g.locked) -- preview while unlocked
    end
end

-- Anchor the heal / shield overlays to the health bar. The health bar fills towards its outer end:
-- reverse fill = it grows to the LEFT, normal fill = it grows to the RIGHT.
local function LayoutPredict(b, L)
    local p = b.predict
    if not p then return end
    local rev = b.health:GetReverseFill() and true or false
    local tex = b.health:GetStatusBarTexture()
    p.clip:ClearAllPoints()
    p.clip:SetAllPoints(b.health)

    local function AnchorAfter(sb, edgeTex)   -- start where edgeTex (a fill texture) ends
        sb:ClearAllPoints()
        sb:SetWidth(L)
        sb:SetReverseFill(rev)
        if rev then
            sb:SetPoint("TOPRIGHT", edgeTex, "TOPLEFT", 0, 0)
            sb:SetPoint("BOTTOMRIGHT", edgeTex, "BOTTOMLEFT", 0, 0)
        else
            sb:SetPoint("TOPLEFT", edgeTex, "TOPRIGHT", 0, 0)
            sb:SetPoint("BOTTOMLEFT", edgeTex, "BOTTOMRIGHT", 0, 0)
        end
    end

    AnchorAfter(p.heal, tex)
    if PREDICT.shieldStyle == "attached" then
        AnchorAfter(p.shield, p.heal:GetStatusBarTexture())
    else
        p.shield:ClearAllPoints()
        p.shield:SetAllPoints(b.health)
        p.shield:SetReverseFill(not rev)      -- fills from the outer end towards the portrait
    end
end

function ns.LayoutBlock(b)
    local c = ns.Cfg(b.unit)
    local g = ns.DB.general
    local root = b.root
    local D, L, H = c.portraitSize, c.barLength, c.barHeight

    root:SetScale(c.scale)
    root:SetSize(D, D)
    root:ClearAllPoints()
    local pos = ns.GetPos(b.unit)
    root:SetPoint("CENTER", UIParent, "CENTER", pos.x / c.scale, pos.y / c.scale)

    -- The bars no longer overlap the portrait: each bar's OUTER (border) edge is `gap` outside the portrait artwork's
    -- canvas edge, so its fill starts a further padX (the 9 px border) away.
    local _, gap, margin = W.PortraitMetrics(D)
    local PX, PY = S.BAR.padX, S.BAR.padY
    local off = margin + gap + PX                     -- root edge -> the fill's near end
    local left, right = b.health, b.power
    if c.mirror then left, right = b.power, b.health end

    left:ClearAllPoints()
    left:SetSize(L, H)
    left:SetPoint("RIGHT", root, "LEFT", -off, 0)
    left:SetReverseFill(true)

    right:ClearAllPoints()
    right:SetSize(L, H)
    right:SetPoint("LEFT", root, "RIGHT", off, 0)
    right:SetReverseFill(false)

    local fontSize = math.max(9, math.floor(H * 0.65))
    for _, bar in ipairs({ b.health, b.power }) do
        local font = bar.text:GetFont()
        bar.text:SetFont(font, fontSize, "OUTLINE")
    end

    b.ring:SetShown(g.showRing)

    -- Laid out FIRST so that nothing below can keep the heal / shield overlays from getting their anchors.
    LayoutPredict(b, L)

    local s = math.max(10, D * 0.26)
    local B = math.max(24, s * 1.5)              -- the frame's badge size; icons are PIP.iconRatio x B, the pip background + ring PIP.ringOverIcon x the icon
    -- portrait layers, pips and icons: an error in here is listed by /cr errors and must not stop the rest of the layout
    ns.Safe(function()
        -- portrait artwork: the 128 canvas is scaled so the RING's outer diameter is D (portraitSize)
        local canvas = W.LayoutPortrait(b.portraitParts, b.portraitFrame, D)

        -- icons around the portrait (2.21.0: docked on the portrait artwork's connection points, never overlapping it)
        b.iconFrame:SetShown(c.showIcons)
        local PS = S.PORTRAIT.slots
        local iconBase = B * PIP.iconRatio
        -- Round pip = background + ring, with the icon on top, all centred on the same docked point. The background + ring
        -- are sized from the icon (2.21.1: icon size x PIP.ringOverIcon), so they always stay a little larger than it.
        local function Badge(bg, obj, slot, iconScale)
            local pc = W.RoundPipCanvasFor(iconBase * iconScale)
            local x, y = W.DockRound(slot, canvas, pc)
            for _, t in ipairs({ bg, bg.border }) do
                t:ClearAllPoints()
                t:SetPoint("CENTER", root, "CENTER", x, y)
                t:SetSize(pc, pc)
            end
            obj:ClearAllPoints()
            obj:SetPoint("CENTER", root, "CENTER", x, y)
            if iconScale then obj:SetSize(iconBase * iconScale, iconBase * iconScale) end
            return x, y
        end
        Badge(b.pvp,      b.pvpIcon, PS.pvp,    1.0)
        Badge(b.combatBG, b.combat,  PS.combat, 1.0)
        Badge(b.leaderBG, b.leader,  PS.leader, 1.0)
        -- level pip: a 2:1 rectangle, the old round pip's size as its height, its north edge on the portrait's south point
        W.SizeLevelPip(b.levelBG, B * 0.6)
        W.DockLevelPip(b.levelBG, root, PS.level, canvas)
        b.level:ClearAllPoints()
        b.level:SetPoint("CENTER", b.levelBG, "CENTER", 0, 0)
        W.DockRect(b.resting, root, PS.resting, canvas)               -- "zZz": no background or border
        b.marker:SetSize(s, s)
        W.DockRect(b.marker, root, PS.marker, canvas)
        if b.happyPip then
            local x, y = Badge(b.happyPip, b.happyFace, PS.happiness, 0.8)
            b.happyHit:ClearAllPoints()
            b.happyHit:SetPoint("CENTER", root, "CENTER", x, y)
            b.happyHit:SetSize(iconBase * PIP.ringOverIcon, iconBase * PIP.ringOverIcon)   -- covers the pip's ring
        end
    end)

    ns.Safe(function()
        -- elite pip: centred on the OUTER end of the health bar (the end away from the portrait), same size as the round pips
        if b.elite then
            local outer = c.mirror and "RIGHT" or "LEFT"      -- mirror = health on the right
            W.PlaceElitePip(b.elite, W.ElitePipCanvas(B * ns.Style.ELITE.frameBadge), b.health, outer, (outer == "LEFT") and -PX or PX, 0)   -- on the border's outer end
        end
    end)

    b.name:ClearAllPoints()
    b.name:SetPoint("TOP", b.health, "BOTTOM", 0, -(PY + 2))
    b.name:SetShown(c.showName)

    if b.sec then
        b.sec:ClearAllPoints()
        b.sec:SetPoint("TOP", root, "BOTTOM", 0, -16)
    end

    ns.LayoutAuras(b, D, not c.mirror)
    ns.LayoutFrameCastBar(b)          -- Target frame only: the cast bar under the health bar / name

    -- unlock overlay extents
    local ext = ns.BarReach(c) + 6
    b.overlay:ClearAllPoints()
    b.overlay:SetPoint("TOPLEFT", root, "TOPLEFT", -ext, 14)
    b.overlay:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", ext, -26)
end
