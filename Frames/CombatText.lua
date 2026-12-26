local ADDON, ns = ...

------------------------------------------------------------
-- Floating combat text beside the Target and Target of Target NAMEPLATES (2.22.0).
--   * Data: UNIT_COMBAT for "target" and "targettarget": everything that happens TO that unit, from anybody.
--   * Replaces the engine's numbers in the world: while general.combatText is on, the CVars below are "0". The values they
--     had are kept in DB.fctCVars (CVars are account-wide) and put back when the option is turned off.
--   * A fixed ring of FontStrings, each with its own AnimationGroup, made once. Nothing is created per hit.
--   * What to show (and everything about secret values) is decided in Logic/CombatText.lua.
-- Options > General, or /cr fct [on|off|test].
------------------------------------------------------------
local API, Logic, W = ns.API, ns.Logic, ns.Widgets
local F = ns.Style.FCT

local CVARS = {}
for _, name in ipairs({ "floatingCombatTextCombatDamage", "floatingCombatTextCombatHealing",
    "floatingCombatTextCombatLogPeriodicSpells", "floatingCombatTextPetMeleeDamage", "floatingCombatTextPetSpellDamage" }) do
    CVARS[#CVARS + 1] = name
    CVARS[#CVARS + 1] = name .. "_v2"       -- the names newer clients (Forever included) use
end

-- unit -> the plate (looked up when needed: the plates build their frames lazily)
local PLATES = { target = "TargetPlate", targettarget = "TotPlate" }

local ev = CreateFrame("Frame")
local holder, pool
local cursor = 0
local step = { target = 0, targettarget = 0 }
local hooked = {}
local active, loggedIn = false, false
local seen = { target = 0, targettarget = 0, drawn = 0, secretAmount = 0, secretEvent = 0 }

local function Clear(unit)
    if not pool then return end
    for i = 1, #pool do
        local fs = pool[i]
        if unit == nil or fs.unit == unit then
            fs.anim:Stop()
            fs:Hide()
            fs.unit = nil
        end
    end
end

local function OnFinished(anim)
    anim.text:Hide()
    anim.text.unit = nil
end

local function Build()
    holder = CreateFrame("Frame", nil, UIParent)
    holder:SetAllPoints(UIParent)
    holder:SetFrameStrata(ns.Style.PLATE.strata)
    holder:SetFrameLevel(F.frameLevel)
    holder:EnableMouse(false)
    local made = {}                 -- assigned to `pool` only when complete
    for i = 1, F.poolSize do
        local fs = W.MakeText(holder, F.size)
        fs.font, fs.size = fs:GetFont(), F.size
        fs:Hide()
        local anim = fs:CreateAnimationGroup()
        local move = anim:CreateAnimation("Translation")
        move:SetOffset(0, F.rise)
        move:SetDuration(F.duration)
        move:SetSmoothing("OUT")
        local fade = anim:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0)
        fade:SetStartDelay(F.fadeDelay)
        fade:SetDuration(F.duration - F.fadeDelay)
        anim.text = fs
        anim:SetScript("OnFinished", OnFinished)
        fs.anim = anim
        made[i] = fs
    end
    pool = made
end

-- The shown plate's root for this unit, or nil.
local function PlateRoot(unit)
    local P = ns[PLATES[unit]]
    if not (P and P.IsShown()) then return nil end
    local root = P.GetRoot()
    if root and not hooked[root] then
        hooked[root] = true
        root:HookScript("OnHide", function() Clear(unit) end)     -- no numbers left floating over nothing
    end
    return root
end

local function Spawn(unit, text, color, size)
    local root = pool and PlateRoot(unit)
    if not root then return end
    cursor = cursor % #pool + 1                       -- the oldest one is reused when all are busy
    local fs = pool[cursor]
    fs.anim:Stop()
    fs.unit = unit

    step[unit] = step[unit] % #F.stagger + 1
    local s = F.stagger[step[unit]]
    local a = F.anchor[unit]
    fs:ClearAllPoints()
    if a.side == "LEFT" then
        fs:SetPoint("RIGHT", root, "LEFT", a.x - s[1], a.y + s[2])
    else
        fs:SetPoint("LEFT", root, "RIGHT", a.x + s[1], a.y + s[2])
    end
    if fs.size ~= size then
        fs:SetFont(fs.font, size, "OUTLINE")
        fs.size = size
    end
    fs:SetTextColor(color[1], color[2], color[3])
    fs:SetText(text)                                  -- may be a secret number: nothing here reads it back
    fs:SetAlpha(1)
    fs:Show()
    fs.anim:Play()
    seen.drawn = seen.drawn + 1
end

local function Show(unit, event, flagText, amount, schoolMask)
    local has, text, color, size = Logic.CombatText(event, flagText, amount, schoolMask)
    if has then Spawn(unit, text, color, size) end
end

local function OnCombat(unit, event, flagText, amount, schoolMask)
    if API.IsSecret(unit) or not PLATES[unit] then return end
    seen[unit] = seen[unit] + 1
    if API.IsSecret(amount) then seen.secretAmount = seen.secretAmount + 1 end
    if API.IsSecret(event) then seen.secretEvent = seen.secretEvent + 1 end
    Show(unit, event, flagText, amount, schoolMask)
end

------------------------------------------------------------
-- The engine's own numbers
------------------------------------------------------------
local function HideEngineNumbers()
    local saved = ns.DB.fctCVars
    for _, name in ipairs(CVARS) do
        local cur = API.CVar.Get(name)
        if cur and cur ~= "0" then
            if saved[name] == nil then saved[name] = cur end     -- remember the FIRST value only
            API.CVar.Set(name, "0")
        end
    end
end

local function RestoreEngineNumbers()
    local saved = ns.DB.fctCVars
    for _, name in ipairs(CVARS) do
        if saved[name] ~= nil and API.CVar.Set(name, saved[name]) then saved[name] = nil end
    end
end
ns.RestoreCombatTextCVars = RestoreEngineNumbers         -- /cr reset: before the saved values are wiped

-- Bring events and CVars in line with the option. Safe to call at any time, any number of times. A CVar write that is
-- refused (combat) is tried again at the next call: PLAYER_REGEN_ENABLED below.
function ns.ApplyCombatText()
    if not (ns.DB and loggedIn) then return end
    if ns.DB.general.combatText then
        HideEngineNumbers()
        if not active then
            if not pool then Build() end     -- an error here leaves the feature inactive (/cr errors)
            active = true
            ev:RegisterUnitEvent("UNIT_COMBAT", "target", "targettarget")
            ev:RegisterEvent("PLAYER_TARGET_CHANGED")
        end
    else
        RestoreEngineNumbers()
        if active then
            active = false
            ev:UnregisterEvent("UNIT_COMBAT")
            ev:UnregisterEvent("PLAYER_TARGET_CHANGED")
            Clear()
        end
    end
end

-- /cr fct test : a few made-up numbers on whichever of the two plates are showing
function ns.TestCombatText()
    if not active then return false end
    local any = false
    for unit in pairs(PLATES) do
        if PlateRoot(unit) then
            any = true
            Show(unit, "WOUND", "", 123, 1)
            Show(unit, "WOUND", "CRITICAL", 456, 4)
            Show(unit, "HEAL", "", 78, 2)
            Show(unit, "DODGE", "", 0, 1)
        end
    end
    return any
end

function ns.DescribeCombatText()
    local out = { "floating combat text: " .. (ns.DB.general.combatText and "ON" or "OFF") }
    out[#out + 1] = "  UNIT_COMBAT received since /reload: target " .. seen.target .. ", target of target " .. seen.targettarget
    out[#out + 1] = "  drawn " .. seen.drawn .. " | secret amount " .. seen.secretAmount .. " | secret event " .. seen.secretEvent
    for _, name in ipairs(CVARS) do
        local v = API.CVar.Get(name)
        if v then out[#out + 1] = "  " .. name .. " = " .. v end
    end
    return out
end

ev:SetScript("OnEvent", function(_, event, ...)
    if event == "UNIT_COMBAT" then
        ns.Safe(OnCombat, ...)
    elseif event == "PLAYER_TARGET_CHANGED" then
        Clear()
    else
        if event == "PLAYER_LOGIN" then loggedIn = true end
        ns.Safe(ns.ApplyCombatText)
    end
end)
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
