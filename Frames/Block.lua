local ADDON, ns = ...

-- Creates the frame ("block") for each unit: every texture, bar, badge and secure button.
-- Layout is in Frames/Layout.lua, updates are in Frames/Bars.lua, Info.lua, Auras.lua ...
local API = ns.API
local S = ns.Style
local GLOW, PREDICT = S.GLOW, S.PREDICT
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

    -- glow fade driver (every unit has one; only GLOW.units get artwork, added below once the bars and portrait exist)
    local gf = CreateFrame("Frame", nil, root)
    b.glowFrame = gf
    b.glowA, b.glowT = { 0, 0 }, { 0, 0 }              -- current / target alpha of glow level 1 (combat) and 2 (threat)
    b.glowR, b.glowG, b.glowB = GLOW.color[1], GLOW.color[2], GLOW.color[3]      -- level 2's current colour
    b.glowTR, b.glowTG, b.glowTB = b.glowR, b.glowG, b.glowB                     -- ... and target colour

    -- bars (not clickable: plain StatusBars take no mouse input)
    b.health = MakeBar(root, 1); W.SetBarLevel(b.health, lvl + 1)
    b.power  = MakeBar(root, 1); W.SetBarLevel(b.power, lvl + 1)

    -- incoming heal / shield overlays (player and target only). They live in a plain holder frame the size of the health
    -- bar, above the health fill AND its border frame (lvl + 2), below the health text.
    -- 2.21.5: the holder does NOT clip any more. SetClipsChildren(true) on it made both overlays invisible in game since the
    -- 2.21.0 bars (proved with /cr predict test / test3: everything shows with clipping off). Clipping is not needed: the heal
    -- calculator is clamped to the MISSING health, so the heal fill never runs past the bar end, and the "end" shield is
    -- SetAllPoints on the bar. (Only the "attached" shield style could overflow; it is not the default.)
    if PREDICT.units[unit] then
        local clip = CreateFrame("Frame", nil, root)
        clip:SetFrameLevel(lvl + 1)
        clip:SetAllPoints(b.health)
        local function Overlay(col)
            local sb = CreateFrame("StatusBar", nil, clip)
            sb:SetFrameLevel(lvl + 3)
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
        tf:SetFrameLevel(lvl + 4)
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

    -- Portrait layers (opaque background, the masked portrait, the class / reaction coloured ring): all share one
    -- 128-style canvas, sized and centred on pf by W.LayoutPortrait (called from LayoutBlock).
    b.portraitParts = W.MakePortrait(pf)
    b.portrait, b.portraitMask, b.ring = b.portraitParts.portrait, b.portraitParts.mask, b.portraitParts.ring

    -- glow artwork (player frame): the portrait's two glow rings and the two glow levels around each bar
    if GLOW.units[unit] then
        W.AddPortraitGlow(b.portraitParts, pf)                 -- everything starts hidden; Frames/Glow.lua colours and fades it
        for _, bar in ipairs({ b.health, b.power }) do W.AddBarGlow(bar) end
    end

    -- status icons
    local icons = CreateFrame("Frame", nil, root)
    icons:SetAllPoints(root)
    icons:SetFrameLevel(lvl + 6)
    b.iconFrame = icons

    -- Draw order inside the icon frame: backgrounds at OVERLAY sublevel 0, icons/text at 2-3,
    -- so an icon always renders ON TOP of its background disc.
    -- A badge = background (PortraitBackground, sublevel 0) + icon (2-3) + ring (PortraitRing, 4).
    -- The border is stored on the background as bg.border and shown/hidden with ShowBadge().
    local function BadgeBG(col) return W.MakeBadgeBG(icons, col) end

    -- PvP: b.pvp is the faction-coloured disc (PortraitBackground); b.pvpIcon is the emblem on top of it.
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

    b.levelBG = W.MakeLevelPip(icons)             -- the level pip is a rectangle (LevelPipBackground / LevelPipBorder)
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
        fmask:SetTexture(ns.TEX .. S.PORTRAIT.mask, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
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
