local ADDON, ns = ...

-- Player frame glow (combat / threat) and the player frame's idle / combat opacity.
-- WHAT to show is decided by Logic.GlowState (Logic/Threat.lua); this file fades it in and out.
local API, Logic = ns.API, ns.Logic
local GLOW = ns.Style.GLOW
local blocks = ns.blocks

function ns.UpdateAlpha()
    local b = blocks.player
    if not b then return end
    local g = ns.DB.general
    if not g.locked then
        b.root:SetAlpha(1)
    elseif API.Unit.AffectingCombat("player") then
        b.root:SetAlpha(g.combatAlpha)
    else
        b.root:SetAlpha(g.idleAlpha)
    end
end

-- Glow state machine (player frame). Two levels fade independently: 1 = combat, 2 = threat. Target state = alpha per level
-- plus level 2's colour; every change takes GLOW.fade seconds. Level 2's colour blends while it is visible; when it is
-- fully faded out a new colour is applied instantly. Level 1 never changes colour.
local W = ns.Widgets

-- Draw one level at its current alpha and colour. Visibility is Show / Hide (hidden at alpha 0) and the fade is the
-- alpha of the colour call, so a colour change can never undo a fade.
local function DrawLevel(b, level)
    local a = b.glowA[level]
    local r, g, bl
    if level == 1 then r, g, bl = GLOW.color[1], GLOW.color[2], GLOW.color[3] else r, g, bl = b.glowR, b.glowG, b.glowB end
    local parts = b.portraitParts
    local key = (level == 1) and "glow1Slices" or "glow2Slices"
    W.SetGlowTexture((level == 1) and parts.glow1 or parts.glow2, r, g, bl, a)
    W.SetGlowSlices(b.health[key], r, g, bl, a)
    W.SetGlowSlices(b.power[key], r, g, bl, a)
end

local function SetThreatColor(b, r, g, bl)
    b.glowR, b.glowG, b.glowB = r, g, bl
    DrawLevel(b, 2)
end

local function Approach(cur, tgt, step)
    if cur < tgt then return math.min(tgt, cur + step) end
    return math.max(tgt, cur - step)
end

local function GlowOnUpdate(self, dt)
    local b = self.block
    local step = dt / GLOW.fade
    local settled = true
    for level = 1, 2 do
        local cur, tgt = b.glowA[level], b.glowT[level]
        if cur ~= tgt then
            cur = Approach(cur, tgt, step)
            b.glowA[level] = cur
            DrawLevel(b, level)
            if cur ~= tgt then settled = false end
        end
    end
    local r = Approach(b.glowR, b.glowTR, step)
    local g = Approach(b.glowG, b.glowTG, step)
    local bl = Approach(b.glowB, b.glowTB, step)
    if r ~= b.glowR or g ~= b.glowG or bl ~= b.glowB then SetThreatColor(b, r, g, bl) end
    if settled and r == b.glowTR and g == b.glowTG and bl == b.glowTB then
        self:SetScript("OnUpdate", nil)
    end
end

-- Glow rules are in Logic.GlowState. Alpha (per level) and the threat colour blend toward the target state.
function ns.UpdateGlow(b)
    if not GLOW.units[b.unit] then return end
    local combat, threat, r, g, bl = Logic.GlowState(ns.DB.general.locked)
    -- no threat glow: keep the last colour so it fades out in that colour
    r  = r  or b.glowTR
    g  = g  or b.glowTG
    bl = bl or b.glowTB
    local T = b.glowT
    if combat == T[1] and threat == T[2] and r == b.glowTR and g == b.glowTG and bl == b.glowTB then return end
    T[1], T[2] = combat, threat
    b.glowTR, b.glowTG, b.glowTB = r, g, bl
    local gf = b.glowFrame
    gf.block = b
    if b.glowA[2] == 0 and threat > 0 then SetThreatColor(b, r, g, bl) end   -- invisible: snap colour
    gf:SetScript("OnUpdate", GlowOnUpdate)
end
