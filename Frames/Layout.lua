local ADDON, ns = ...

-- Sizes and positions everything inside a block. Out of combat only (protected frames).
local API = ns.API
local S = ns.Style
local ART, GLOW, PREDICT, PIP = S.ART, S.GLOW, S.PREDICT, S.PIP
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

function ns.ApplyLock(b)
    local c = ns.Cfg(b.unit)
    local g = ns.DB.general
    local root = b.root
    local L = c.barLength - c.portraitSize * c.barOverlap / 100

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
    local R = D / 2

    root:SetScale(c.scale)
    root:SetSize(D, D)
    root:ClearAllPoints()
    local pos = ns.GetPos(b.unit)
    root:SetPoint("CENTER", UIParent, "CENTER", pos.x / c.scale, pos.y / c.scale)

    local overlap = D * c.barOverlap / 100
    local left, right = b.health, b.power
    if c.mirror then left, right = b.power, b.health end

    left:ClearAllPoints()
    left:SetSize(L, H)
    left:SetPoint("RIGHT", root, "LEFT", overlap, 0)
    left:SetReverseFill(true)

    right:ClearAllPoints()
    right:SetSize(L, H)
    right:SetPoint("LEFT", root, "RIGHT", -overlap, 0)
    right:SetReverseFill(false)

    local fontSize = math.max(9, math.floor(H * 0.65))
    for _, bar in ipairs({ b.health, b.power }) do
        local font = bar.text:GetFont()
        bar.text:SetFont(font, fontSize, "OUTLINE")
    end

    b.ring:SetShown(g.showRing)

    -- portrait artwork: scale the 256 canvas so the chosen inset lands on the portrait diameter
    local S = D * ART.size / (ART.size - 2 * ART.fitInset)
    local function Fit(t, size)
        t:ClearAllPoints()
        t:SetPoint("CENTER", b.portraitFrame, "CENTER", 0, 0)
        t:SetSize(size, size)
    end
    for _, t in ipairs({ b.ring, b.border }) do Fit(t, S) end
    -- portrait, its mask and the dark backdrop shrink together so the mask edge stays aligned
    for _, t in ipairs({ b.portrait, b.portraitMask }) do Fit(t, S * ART.portraitScale) end
    Fit(b.disk, S * ART.portraitScale + 2 * ART.backingPad)   -- a little larger than the portrait, like the bar backdrops
    b.border:SetShown(ART.showBorder)
    -- opaque disc: as wide as the portrait backdrop and (when shown) the ring / border artwork
    do
        local solid = S * ART.portraitScale + 2 * ART.backingPad
        local inset
        if g.showRing then inset = ART.ringInset end
        if ART.showBorder then inset = math.min(inset or ART.borderInset, ART.borderInset) end
        if inset then solid = math.max(solid, S * (ART.size - 2 * inset) / ART.size) end
        Fit(b.solid, solid)
    end

    -- glow artwork: ring glow scales with the ring canvas; bar glow is a 9-slice hugging each bar
    Fit(b.glowRing, S * GLOW.ringSize / ART.size)
    b.glowRing:ClearAllPoints()
    b.glowRing:SetPoint("CENTER", b.portraitFrame, "CENTER", 0, 0)
    for i, bar in ipairs({ b.health, b.power }) do
        local s, e = b.glowBars[i], GLOW.barEdge
        for _, t in pairs(s) do t:ClearAllPoints() end
        -- corners: fixed e x e squares just outside each bar corner
        s.TL:SetSize(e, e); s.TL:SetPoint("BOTTOMRIGHT", bar, "TOPLEFT", 0, 0)
        s.TR:SetSize(e, e); s.TR:SetPoint("BOTTOMLEFT",  bar, "TOPRIGHT", 0, 0)
        s.BL:SetSize(e, e); s.BL:SetPoint("TOPRIGHT",    bar, "BOTTOMLEFT", 0, 0)
        s.BR:SetSize(e, e); s.BR:SetPoint("TOPLEFT",     bar, "BOTTOMRIGHT", 0, 0)
        -- edges: e thick, stretched along the bar side
        s.T:SetHeight(e); s.T:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 0); s.T:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 0)
        s.B:SetHeight(e); s.B:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 0); s.B:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, 0)
        s.L:SetWidth(e);  s.L:SetPoint("TOPRIGHT", bar, "TOPLEFT", 0, 0);   s.L:SetPoint("BOTTOMRIGHT", bar, "BOTTOMLEFT", 0, 0)
        s.R:SetWidth(e);  s.R:SetPoint("TOPLEFT", bar, "TOPRIGHT", 0, 0);   s.R:SetPoint("BOTTOMLEFT", bar, "BOTTOMRIGHT", 0, 0)
    end

    -- icons around the portrait
    b.iconFrame:SetShown(c.showIcons)
    local s = math.max(10, D * 0.26)
    local function Place(obj, deg, size, push)
        local rad = math.rad(deg)
        obj:ClearAllPoints()
        obj:SetPoint("CENTER", root, "CENTER", math.cos(rad) * R * (push or 1), math.sin(rad) * R * (push or 1))
        if size then obj:SetSize(size, size) end
    end
    -- Badge = background + icon + border, all centred on the same point of the portrait edge.
    local B    = math.max(24, s * 1.5)                          -- outer (border) diameter
    local C    = B * PIP.size / (PIP.size - 2 * PIP.fitInset)   -- size of the 64-style canvas
    local disc = B * PIP.discRatio                              -- visible background diameter
    -- iconScale: icon size as a fraction of the disc (ignored for text).
    -- badgeScale: shrinks/grows only the background + border, never the contents.
    local function Badge(bg, obj, deg, iconScale, badgeScale)
        local rad = math.rad(deg)
        local x, y = math.cos(rad) * R, math.sin(rad) * R
        for _, t in ipairs({ bg, bg.border }) do
            t:ClearAllPoints()
            t:SetPoint("CENTER", root, "CENTER", x, y)
            t:SetSize(C * (badgeScale or 1), C * (badgeScale or 1))
        end
        obj:ClearAllPoints()
        obj:SetPoint("CENTER", root, "CENTER", x, y)
        if iconScale then obj:SetSize(disc * iconScale, disc * iconScale) end   -- unaffected by badgeScale
        return x, y
    end
    Badge(b.pvp,       b.pvpIcon,  45,  1.0, 0.6)
    Badge(b.combatBG,  b.combat,   135, 1.0, 0.6)
    Badge(b.leaderBG,  b.leader,  -135, 1.0, 0.6)
    Badge(b.levelBG,   b.level,   -90, nil, 0.6)               -- text keeps its font size; badge is 75%
    Place(b.resting, -45, nil)                                  -- "zZz": no background or border
    Place(b.marker,  90,  s * 1.0, 1.05)
    if b.happyPip then
        local x, y = Badge(b.happyPip, b.happyFace, -30, 1.0, 0.6)
        b.happyHit:ClearAllPoints()
        b.happyHit:SetPoint("CENTER", root, "CENTER", x, y)
        b.happyHit:SetSize(B, B)
    end

    -- elite pip: centred on the OUTER end of the health bar (the end away from the portrait), same badge size as the level
    if b.elite then
        local outer = c.mirror and "RIGHT" or "LEFT"      -- mirror = health on the right
        W.PlaceElitePip(b.elite, C * ns.Style.ELITE.frameBadge, b.health, outer, 0, 0)
    end

    b.name:ClearAllPoints()
    b.name:SetPoint("TOP", b.health, "BOTTOM", 0, -2)
    b.name:SetShown(c.showName)

    if b.sec then
        b.sec:ClearAllPoints()
        b.sec:SetPoint("TOP", root, "BOTTOM", 0, -16)
    end

    ns.LayoutAuras(b, L, overlap, D, not c.mirror)
    LayoutPredict(b, L)
    ns.LayoutFrameCastBar(b)          -- Target frame only: the cast bar under the health bar / name

    -- unlock overlay extents
    local ext = L - overlap + 6
    b.overlay:ClearAllPoints()
    b.overlay:SetPoint("TOPLEFT", root, "TOPLEFT", -ext, 14)
    b.overlay:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", ext, -26)
end
