local ADDON, ns = ...

-- Creates the frame ("block") for each unit: every texture, bar, badge and secure button.
-- Layout is in Frames/Layout.lua, updates are in Frames/Bars.lua, Info.lua, Auras.lua ...
local API = ns.API
local S = ns.Style
local ART, GLOW, PREDICT, PIP, BADGE_BG = S.ART, S.GLOW, S.PREDICT, S.PIP, S.BADGE_BG
local W = ns.Widgets
local MakeBar, MakeText, SavePosition = W.MakeBar, W.MakeText, W.SavePosition
local HAPPY_TEX = API.Pet.TEXTURE
local blocks = ns.blocks

------------------------------------------------------------
-- Block creation
------------------------------------------------------------
local function CreateBlock(unit)
    local b = { unit = unit }

    local root = CreateFrame("Button", "CenterResources_" .. unit, UIParent, "SecureUnitButtonTemplate")
    b.root = root
    root.unit = unit
    root:SetFrameStrata("LOW")
    root:SetAttribute("unit", unit)
    root:SetAttribute("*type1", "target")
    root:SetAttribute("*type2", "togglemenu")
    root:RegisterForClicks("AnyUp")
    root:RegisterForDrag("LeftButton")
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    local lvl = root:GetFrameLevel()

    -- combat glow: sits behind everything else on the frame
    local gf = CreateFrame("Frame", nil, root)
    gf:SetAllPoints(root)
    gf:SetFrameLevel(lvl)
    gf:SetAlpha(0)
    b.glowFrame = gf
    b.glowTA, b.glowR, b.glowG, b.glowB = 0, GLOW.color[1], GLOW.color[2], GLOW.color[3]
    b.glowTR, b.glowTG, b.glowTB = b.glowR, b.glowG, b.glowB
    b.glowRing = gf:CreateTexture(nil, "BACKGROUND")
    b.glowRing:SetTexture(ns.TEX .. GLOW.ringFile)
    b.glowRing:SetVertexColor(unpack(GLOW.color))
    -- bar glow = 8 slices per bar (TL, T, TR, L, R, BL, B, BR); texcoords come from the 272x32 file
    local e, tw, th = GLOW.barEdge, GLOW.barTexW, GLOW.barTexH
    local u1, u2, v1, v2 = e / tw, 1 - e / tw, e / th, 1 - e / th
    local SLICES = {   -- name, left, right, top, bottom texcoords
        TL = { 0,  u1, 0,  v1 }, T = { u1, u2, 0,  v1 }, TR = { u2, 1, 0,  v1 },
        L  = { 0,  u1, v1, v2 },                          R  = { u2, 1, v1, v2 },
        BL = { 0,  u1, v2, 1  }, B = { u1, u2, v2, 1  }, BR = { u2, 1, v2, 1  },
    }
    b.glowBars = {}
    for i = 1, 2 do
        local set = {}
        for name, tc in pairs(SLICES) do
            local t = gf:CreateTexture(nil, "BACKGROUND")
            t:SetTexture(ns.TEX .. GLOW.barFile)
            t:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
            t:SetVertexColor(unpack(GLOW.color))
            set[name] = t
        end
        b.glowBars[i] = set
    end

    -- bars (not clickable: plain StatusBars take no mouse input)
    b.health = MakeBar(root); b.health:SetFrameLevel(lvl + 1)
    b.power  = MakeBar(root); b.power:SetFrameLevel(lvl + 1)

    -- incoming heal / shield overlays (player and target only). They live in a clipping frame the
    -- size of the health bar, above the health fill but below the portrait and the health text.
    if PREDICT.units[unit] then
        local clip = CreateFrame("Frame", nil, root)
        clip:SetFrameLevel(lvl + 1)
        clip:SetClipsChildren(true)
        local function Overlay(col)
            local sb = CreateFrame("StatusBar", nil, clip)
            sb:SetFrameLevel(lvl + 2)
            sb:SetStatusBarTexture(ns.FLAT)
            sb:SetStatusBarColor(col[1], col[2], col[3], col[4])
            sb:SetMinMaxValues(0, 1)
            sb:SetValue(0)
            return sb
        end
        b.predict = { clip = clip, heal = Overlay(PREDICT.healColor), shield = Overlay(PREDICT.shieldColor) }
        b.predict.calc = API.Health.MakePredictionCalculator(PREDICT.shieldStyle == "attached")
        -- keep the health text above the overlays
        local tf = CreateFrame("Frame", nil, root)
        tf:SetAllPoints(b.health)
        tf:SetFrameLevel(lvl + 3)
        b.predict.textFrame = tf
        if pcall(b.health.text.SetParent, b.health.text, tf) then
            b.health.text:ClearAllPoints()
            b.health.text:SetPoint("CENTER", b.health, "CENTER")
        end
    end

    -- portrait, masked into a circle, above the bars
    local pf = CreateFrame("Frame", nil, root)
    pf:SetAllPoints(root)
    pf:SetFrameLevel(lvl + 3)
    b.portraitFrame = pf

    -- Every portrait layer is sized in LayoutBlock to the same 256-style canvas, centred on pf.
    -- fully opaque black disc as wide as the portrait ring: hides glow / bar ends behind the portrait
    b.solid = pf:CreateTexture(nil, "BACKGROUND", nil, -8)
    b.solid:SetTexture(ns.TEX .. ART.mask)
    b.solid:SetVertexColor(0, 0, 0, 1)

    b.disk = pf:CreateTexture(nil, "BACKGROUND")           -- dark backdrop behind the portrait
    b.disk:SetTexture(ns.TEX .. ART.mask)
    b.disk:SetVertexColor(unpack(ART.backingColor))

    b.portrait = pf:CreateTexture(nil, "ARTWORK")          -- the 3D/2D portrait, under the frame
    b.portraitMask = pf:CreateMaskTexture()
    b.portraitMask:SetTexture(ns.TEX .. ART.mask, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    b.portrait:AddMaskTexture(b.portraitMask)

    b.ring = pf:CreateTexture(nil, "OVERLAY", nil, 1)      -- class/reaction coloured ring
    b.ring:SetTexture(ns.TEX .. ART.ring)

    b.border = pf:CreateTexture(nil, "OVERLAY", nil, 2)    -- bevelled border, on top of the ring
    b.border:SetTexture(ns.TEX .. ART.border)
    b.border:SetVertexColor(unpack(ART.borderColor))       -- gold; the greyscale bevel survives the tint

    -- status icons
    local icons = CreateFrame("Frame", nil, root)
    icons:SetAllPoints(root)
    icons:SetFrameLevel(lvl + 6)
    b.iconFrame = icons

    -- Draw order inside the icon frame: backgrounds at OVERLAY sublevel 0, icons/text at 2-3,
    -- so an icon always renders ON TOP of its background disc.
    -- A badge = background (pip_background, sublevel 0) + icon (2-3) + border (pip_border, 4).
    -- The border is stored on the background as bg.border and shown/hidden with ShowBadge().
    local function BadgeBG(col) return W.MakeBadgeBG(icons, col) end

    -- PvP: b.pvp is the faction-coloured disc (Pip.tga); b.pvpIcon is the emblem on top of it.
    b.pvp = BadgeBG()
    b.pvpIcon = icons:CreateTexture(nil, "OVERLAY", nil, 2)
    b.pvpIcon:Hide()

    b.combatBG = BadgeBG()
    b.combat = icons:CreateTexture(nil, "OVERLAY", nil, 2)
    b.combat:SetTexture("Interface\\CharacterFrame\\UI-StateIcon")
    b.combat:SetTexCoord(0.5, 1, 0, 0.484375)

    b.leaderBG = BadgeBG()
    b.leader = icons:CreateTexture(nil, "OVERLAY", nil, 2)
    b.leader:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")

    b.marker = icons:CreateTexture(nil, "OVERLAY")
    b.marker:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")

    b.resting = MakeText(icons, 14)
    b.resting:SetText("zZz")
    b.resting:SetTextColor(0.6, 0.8, 1)
    b.resting:SetDrawLayer("OVERLAY", 3)

    b.levelBG = BadgeBG()
    b.level = MakeText(icons, 12)
    b.level:SetDrawLayer("OVERLAY", 3)
    b.name  = MakeText(icons, 12)

    -- elite pip (Target frame only): at the outer end of the health bar. Its own frame, so it stays visible when
    -- "Show status icons" is off. Placed in LayoutBlock, shown by ns.UpdateInfo.
    if unit == "target" then
        local ef = CreateFrame("Frame", nil, root)
        ef:SetAllPoints(root)
        ef:SetFrameLevel(lvl + 6)
        b.elite = W.MakeElitePip(ef)
    end

    -- secondary resource row (player only)
    b.pips = {}
    if unit == "player" then
        b.sec = CreateFrame("Frame", nil, root)
        b.sec:SetFrameLevel(lvl + 2)
    end

    -- aura containers (the engine's AuraContainer widgets are created in ns.UpdateAuras)
    b.auraSets = {
        debuffs = { filter = "HARMFUL", container = CreateFrame("Frame", nil, root) },
        buffs   = { filter = "HELPFUL", container = CreateFrame("Frame", nil, root) },
    }
    for _, set in pairs(b.auraSets) do
        set.container:SetSize(1, 1)
        set.container:SetFrameLevel(lvl + 2)
    end

    if unit == "pet" then
        b.happyPip = BadgeBG()                                   -- mood-coloured disc
        b.happyFace = icons:CreateTexture(nil, "OVERLAY", nil, 2) -- face, drawn on top of the disc
        b.happyFace:SetTexture(HAPPY_TEX)
        -- Draw the face untinted. (Tinting it dark turned the whole square cell black, because
        -- the happiness texture has no transparent background.) A circle mask trims the square
        -- cell so only a round face sits on the coloured disc.
        b.happyFace:SetVertexColor(1, 1, 1, 1)
        local fmask = icons:CreateMaskTexture()
        fmask:SetAllPoints(b.happyFace)
        fmask:SetTexture(ns.TEX .. "Mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        b.happyFace:AddMaskTexture(fmask)
        b.happyFace:Hide()

        -- invisible hover area for the tooltip; clicks fall through to the unit frame
        local hit = CreateFrame("Frame", nil, icons)
        hit:SetFrameLevel(icons:GetFrameLevel() + 2)
        hit:EnableMouse(true)
        if hit.SetPropagateMouseClicks then
            pcall(hit.SetPropagateMouseClicks, hit, true)
        elseif hit.SetPassThroughButtons then
            pcall(hit.SetPassThroughButtons, hit, "LeftButton", "RightButton", "MiddleButton", "Button4", "Button5")
        end
        hit:SetScript("OnEnter", function() ns.ShowHappinessTooltip(b) end)
        hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
        hit:Hide()
        b.happyHit = hit
    end

    -- unlock overlay
    local ov = CreateFrame("Frame", nil, root)
    ov:SetFrameLevel(lvl + 8)
    local ot = ov:CreateTexture(nil, "BACKGROUND")
    ot:SetAllPoints()
    ot:SetColorTexture(0.2, 1, 0.2, 0.18)
    ov.label = MakeText(ov, 12)
    ov.label:SetPoint("TOP", 0, -2)
    ov.label:SetText((ns.UNIT_LABELS[unit] or (unit:sub(1, 1):upper() .. unit:sub(2))) .. " - drag to move")
    ov:Hide()
    b.overlay = ov

    -- scripts
    root:SetScript("OnDragStart", function(self)
        if not ns.DB.general.locked and not API.InCombatLockdown() then self:StartMoving() end
    end)
    root:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self:SetUserPlaced(false)
        SavePosition(b)
    end)
    root:SetScript("OnEnter", function(self)
        if API.Unit.Exists(unit) then
            ns.AnchorTooltip(b)
            pcall(GameTooltip.SetUnit, GameTooltip, unit)
            GameTooltip:Show()
        end
    end)
    root:SetScript("OnLeave", function() GameTooltip:Hide() end)
    root:HookScript("OnShow", function() ns.Safe(ns.UpdateBlock, b) end)

    blocks[unit] = b
    return b
end

function ns.InitBlocks()
    for _, unit in ipairs(ns.UNITS) do CreateBlock(unit) end
end
