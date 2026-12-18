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

-- bgAlpha: opacity of the black background behind the bar (default 0.6; the Target / ToT plates pass 1 = solid)
function W.MakeBar(parent, bgAlpha)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture(ns.FLAT)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", -1, 1)
    bg:SetPoint("BOTTOMRIGHT", 1, -1)
    bg:SetColorTexture(0, 0, 0, bgAlpha or 0.6)
    bar.text = W.MakeText(bar, 11)
    bar.text:SetPoint("CENTER")
    return bar
end

local BAR_TEX = ns.TEX .. "Bar"     -- built once (the old code joined the two strings on every call)
function W.BarPath()
    return (ns.DB.general.barStyle == "flat") and ns.FLAT or BAR_TEX
end

-- A round badge: opaque disc (Pip texture) + border. Both start hidden; size/position them yourself
-- (both textures share the same size) and show them with W.ShowBadge. `col` = disc colour.
-- Used by the unit frames' status pips (level, PvP, combat...) and by the nameplate list panel.
function W.MakeBadgeBG(parent, col)
    local PIP, BADGE_BG = ns.Style.PIP, ns.Style.BADGE_BG
    local c = col or BADGE_BG
    local t = parent:CreateTexture(nil, "OVERLAY", nil, 0)
    t:SetTexture(ns.TEX .. PIP.bg)
    t:SetVertexColor(c[1], c[2], c[3], 1)   -- always opaque
    t:SetAlpha(1)
    t:Hide()
    t.border = parent:CreateTexture(nil, "OVERLAY", nil, 4)
    t.border:SetTexture(ns.TEX .. PIP.border)
    t.border:SetVertexColor(unpack(PIP.borderColor))
    t.border:Hide()
    return t
end

-- ELITE PIP (2.18.0): a badge (W.MakeBadgeBG: black disc + border) with the elite artwork on top (bg.icon).
-- Size / place it with W.PlaceElitePip, show it with W.SetElitePip(bg, "gold" | "silver" | nil).
function W.MakeElitePip(parent)
    local bg = W.MakeBadgeBG(parent)
    bg.icon = parent:CreateTexture(nil, "OVERLAY", nil, 2)       -- between the disc (0) and the border (4)
    bg.icon:Hide()
    return bg
end

-- canvas = the badge's artwork canvas size (as for the level pip); point / rel / relPoint / x / y = where its centre goes.
function W.PlaceElitePip(bg, canvas, rel, relPoint, x, y)
    local PIP, E = ns.Style.PIP, ns.Style.ELITE
    local icon = canvas * (PIP.size - 2 * PIP.bgInset) / PIP.size * E.iconScale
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
