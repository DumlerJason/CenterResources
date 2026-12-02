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

-- Glow state machine. Target state = (alpha, r, g, b); every change takes GLOW.fade seconds.
-- Colours blend while visible; when the glow is fully faded out a new colour is applied instantly.
local function SetGlowColor(b, r, g, bl)
    b.glowR, b.glowG, b.glowB = r, g, bl
    b.glowRing:SetVertexColor(r, g, bl)
    for _, set in ipairs(b.glowBars) do
        for _, t in pairs(set) do t:SetVertexColor(r, g, bl) end
    end
end

local function Approach(cur, tgt, step)
    if cur < tgt then return math.min(tgt, cur + step) end
    return math.max(tgt, cur - step)
end

local function GlowOnUpdate(self, dt)
    local b = self.block
    local step = dt / GLOW.fade
    local a = Approach(self:GetAlpha(), b.glowTA, step)
    self:SetAlpha(a)
    local r = Approach(b.glowR, b.glowTR, step)
    local g = Approach(b.glowG, b.glowTG, step)
    local bl = Approach(b.glowB, b.glowTB, step)
    if r ~= b.glowR or g ~= b.glowG or bl ~= b.glowB then SetGlowColor(b, r, g, bl) end
    if a == b.glowTA and r == b.glowTR and g == b.glowTG and bl == b.glowTB then
        self:SetScript("OnUpdate", nil)
    end
end

-- Glow rules are in Logic.GlowState. Alpha and colour blend toward the target state.
function ns.UpdateGlow(b)
    if not GLOW.units[b.unit] then return end
    local ta, r, g, bl = Logic.GlowState(ns.DB.general.locked)
    -- no glow: keep the last colour so it fades out in that colour
    r  = r  or b.glowTR or GLOW.color[1]
    g  = g  or b.glowTG or GLOW.color[2]
    bl = bl or b.glowTB or GLOW.color[3]
    if ta == b.glowTA and r == b.glowTR and g == b.glowTG and bl == b.glowTB then return end
    b.glowTA, b.glowTR, b.glowTG, b.glowTB = ta, r, g, bl
    local gf = b.glowFrame
    gf.block = b
    if gf:GetAlpha() == 0 and ta > 0 then SetGlowColor(b, r, g, bl) end   -- invisible: snap colour
    gf:SetScript("OnUpdate", GlowOnUpdate)
end
