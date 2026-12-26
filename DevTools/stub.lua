-- Stub WoW environment: dummy widgets that record every call, plus a scripted world.
local G = _G
TRACE = {}
local function T(s) TRACE[#TRACE + 1] = s end
STUB_T = T

-- ---- secret values: any arithmetic / comparison / concat raises, like Midnight's secrets
SECRET_HITS = {}
local function sfail(kind)
    local info = debug.getinfo(3, "Sl")
    local where = info and (info.short_src .. ":" .. info.currentline) or "?"
    SECRET_HITS[where] = kind
    error("secret " .. kind, 3)
end
SECRET = setmetatable({ __secret = true }, {
    __lt = function() sfail("compare") end, __le = function() sfail("compare") end,
    __add = function() sfail("math") end, __sub = function() sfail("math") end,
    __mul = function() sfail("math") end, __div = function() sfail("math") end,
    __concat = function() sfail("concat") end, __unm = function() sfail("math") end,
    __len = function() sfail("len") end,
})
function issecretvalue(v) return type(v) == "table" and rawget(v, "__secret") == true end

local function ser(v, depth)
    depth = depth or 0
    local t = type(v)
    if t == "table" then
        if rawget(v, "__dummy") then return v.__name end
        if rawget(v, "__secret") then return "<secret>" end
        if depth > 3 then return "{...}" end
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        local parts = {}
        for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. ser(v[k], depth + 1) end
        return "{" .. table.concat(parts, ",") .. "}"
    elseif t == "function" then return "function"
    elseif t == "number" then return string.format("%.5g", v)
    else return tostring(v) end
end
SER = ser

local counter, ALLFRAMES = 0, {}
ALL = ALLFRAMES
local RET = {
    GetFrameLevel = function(o) return o.__level or 5 end,
    GetAlpha = function(o) return o.__alpha or 1 end,
    GetScale = function() return 1 end,
    GetCenter = function(o) if o.__name:find("^UIParent") then return 640, 360 end return 600, 400 end,
    GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end,
    GetReverseFill = function(o) return o.__rev or false end,
    GetStatusBarColor = function(o) local c = o.__sbc; if c then return c[1], c[2], c[3], c[4] end return 1, 1, 1, 1 end,
    GetStatusBarTexture = function(o) o.__tex = o.__tex or STUB_NEW("tex", o.__name .. ".fill"); return o.__tex end,
    GetWidth = function() return 100 end, GetHeight = function() return 20 end,
    GetClipsChildren = function(o) return o.__clips or false end,
    IsShown = function(o) return o.__shown ~= false end,
    IsVisible = function(o) return o.__shown ~= false end,
}
local SETS = {
    SetAlpha = function(o, a) o.__alpha = a end,
    SetFrameLevel = function(o, l) o.__level = l end,
    SetVertexColor = function(o, r, g, b, a) o.__vc = { r, g, b, a } end,
    SetTexCoord = function(o, ...) o.__tc = { ... } end,
    SetStatusBarColor = function(o, r, g, b, a) o.__sbc = { r, g, b, a } end,
    SetReverseFill = function(o, r) o.__rev = r end,
    SetClipsChildren = function(o, c) o.__clips = c and true or false end,
    Show = function(o) o.__shown = true end, Hide = function(o) o.__shown = false end,
    SetShown = function(o, s) o.__shown = s and true or false end,
}
local meta = {}
meta.__index = function(o, k)
    if type(k) == "string" and k:match("^[A-Z]") then
        return function(self, ...)
            local args = { ... }
            local parts = {}
            for i = 1, select("#", ...) do parts[i] = ser(args[i]) end
            T(self.__name .. ":" .. k .. "(" .. table.concat(parts, ", ") .. ")")
            if k == "SetScript" or k == "HookScript" then
                self.__scripts = self.__scripts or {}
                self.__scripts[args[1]] = args[2]
            end
            if SETS[k] then SETS[k](self, ...) end
            if self.__hooks and self.__hooks[k] then for _, h in ipairs(self.__hooks[k]) do h(self, ...) end end
            local r = RET[k]
            if r then return r(self, ...) end
            if k == "AddAuraGroup" and args[3] and args[3].initializeFrame then
                local btn = STUB_NEW("button", self.__name .. ".btn")
                args[3].initializeFrame(btn)
            end
            if k == "GetThumbTexture" then return STUB_NEW("texture", self.__name .. ".thumb") end
            if k == "CreateAnimationGroup" or k == "CreateAnimation" then return STUB_NEW("anim", self.__name .. ".anim") end
            if k == "CreateTexture" or k == "CreateFontString" or k == "CreateMaskTexture" then
                return STUB_NEW(k:sub(7):lower(), self.__name .. "." .. k:sub(7):lower())
            end
            return nil
        end
    end
    return nil
end
function STUB_NEW(kind, name)
    counter = counter + 1
    local o = setmetatable({ __dummy = true, __name = (name or kind) .. "#" .. counter }, meta)
    ALLFRAMES[#ALLFRAMES + 1] = o
    return o
end
function CreateFrame(kind, name, parent, template)
    local o = STUB_NEW(kind, name or ("anon" .. kind))
    T("CreateFrame(" .. tostring(kind) .. ", " .. tostring(name) .. ", " .. ser(parent) .. ", " .. tostring(template) .. ") -> " .. o.__name)
    if name then _G[name] = o end
    return o
end
UIParent = STUB_NEW("frame", "UIParent")
GameTooltip = STUB_NEW("frame", "GameTooltip")
GameFontNormalSmall = STUB_NEW("font", "GameFontNormalSmall")
function CreateFont(name) local f = STUB_NEW("font", name); _G[name] = f; return f end
function hooksecurefunc(f, m, fn)
    T("hooksecurefunc(" .. ser(f) .. "," .. tostring(m) .. ")")
    if type(f) == "table" and f.__dummy and type(m) == "string" and type(fn) == "function" then   -- a widget's own method
        f.__hooks = f.__hooks or {}
        f.__hooks[m] = f.__hooks[m] or {}
        table.insert(f.__hooks[m], fn)
    end
    if type(f) == "table" and type(m) == "string" and fn then      -- really hook it, like the game does
        local orig = f[m]
        if type(orig) == "function" then
            rawset(f, m, function(self, ...) local r = orig(self, ...); fn(self, ...); return r end)
        end
    end
end
function RegisterUnitWatch(f) T("RegisterUnitWatch(" .. ser(f) .. ")") end
function UnregisterUnitWatch(f) T("UnregisterUnitWatch(" .. ser(f) .. ")") end
function unpack_(...) return ... end
unpack = unpack or table.unpack
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
debugstack = nil
function print(...) local p = {} for i = 1, select("#", ...) do p[i] = ser((select(i, ...))) end T("PRINT " .. table.concat(p, " ")) end
SlashCmdList = {}
TICKERS = {}
TIMERS = {}
C_Timer = { NewTicker = function(sec, fn) TICKERS[#TICKERS + 1] = fn; T("NewTicker(" .. sec .. ")") end,
            After = function(sec, fn) TIMERS[#TIMERS + 1] = fn end }
function FLUSH_TIMERS() local q = TIMERS; TIMERS = {}; for _, fn in ipairs(q) do fn() end end
Enum = {
    StatusBarInterpolation = { ExponentialEaseOut = 7 },
    UnitIncomingHealClampMode = { MissingHealth = 0, MaximumHealth = 1 },
    UnitDamageAbsorbClampMode = { MissingHealth = 0, MissingHealthWithoutIncomingHeals = 1, MaximumHealth = 2 },
    NumericRuleFormatRounding = { Nearest = 0, Up = 1, Down = 2 },
    PowerType = { ComboPoints = 4, HolyPower = 9 },
    CustomAuraButtonDispelTypeTextureStyle = { Border = 1 },
}
C_StringUtil = { CreateNumericRuleFormatter = function() return STUB_NEW("fmt", "formatter") end }
RAID_CLASS_COLORS = { HUNTER = { r = 0.67, g = 0.83, b = 0.45 }, MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
FACTION_BAR_COLORS = { [2] = { r = 0.8, g = 0.1, b = 0.1 }, [4] = { r = 0.9, g = 0.9, b = 0.1 }, [5] = { r = 0.1, g = 0.8, b = 0.1 } }
PowerBarColor = { MANA = { r = 0, g = 0, b = 1 }, FOCUS = { r = 1, g = 0.5, b = 0.25 }, [0] = { r = 0, g = 0, b = 1 } }
function AbbreviateNumbers(v) if issecretvalue(v) then return "<abbr secret>" end return "A" .. string.format("%d", v) end
function GetFileIDFromPath(p) return 1234 end

-- ---- scripted world
WORLD = nil
local function U(unit) return WORLD.units[unit] or { exists = false } end
local function F(name, field, default)
    _G[name] = function(unit, ...)
        local u = U(unit)
        local v = u[field]
        if v == nil then v = default end
        if type(v) == "function" then return v(unit, ...) end
        return v
    end
end
F("UnitExists", "exists", false); F("UnitName", "name"); F("UnitLevel", "level", 1); F("UnitGUID", "guid")
F("UnitIsPlayer", "isPlayer", false); F("UnitIsTapDenied", "tapped", false); F("UnitFactionGroup", "faction"); F("UnitIsFriend", "isFriend", false)
F("UnitPlayerControlled", "playerControlled", false)
F("UnitIsDeadOrGhost", "dead", false); F("UnitIsPVP", "pvp", false); F("UnitIsPVPFreeForAll", "ffa", false)
F("UnitIsGroupLeader", "leader", false); F("UnitAffectingCombat", "combat", false); F("GetRaidTargetIndex", "marker")
F("UnitHealth", "health", 100); F("UnitHealthMax", "healthMax", 100)
F("UnitPowerMax", "powerMax", 50)
function UnitCanAttack(attacker, target) local v = U(target).canAttack; if v == nil then v = false end; return v end
function UnitClass(unit) local u = U(unit); return u.className or "Hunter", u.class end
function UnitReaction(unit, to) return U(unit).reaction end
function UnitIsUnit(a, b) return a == b or (WORLD.same and WORLD.same[a .. "|" .. b]) or false end
function UnitPowerType(unit) local u = U(unit); return u.powerType or 0, u.powerToken or "MANA" end
function UnitPower(unit, t) local u = U(unit); return u.power or 25 end
function IsResting() return WORLD.resting or false end
function SetPortraitTexture(tex, unit) T("SetPortraitTexture(" .. SER(tex) .. "," .. tostring(unit) .. ")") end
function SetRaidTargetIconTexture(tex, i) T("SetRaidTargetIconTexture(" .. SER(tex) .. "," .. SER(i) .. ")") end
function InCombatLockdown() return WORLD.lockdown or false end
function UnitSelectionColor(unit) local u = U(unit); local c = u.sel or { 1, 1, 0 }; return c[1], c[2], c[3] end
function UnitThreatSituation(unit) local t = WORLD.threat; if type(t) == "function" then return t() end return t end
function GetThreatStatusColor(s) return 0.1 * s, 0.2, 0.3 end
function CreateUnitHealPredictionCalculator()
    local c = STUB_NEW("calc", "calc"); return c
end
function UnitGetDetailedHealPrediction(unit, src, calc) T("UnitGetDetailedHealPrediction(" .. unit .. ")") end
C_PetInfo = { GetPetHappiness = function() return WORLD.happiness, 40, 1 end }
RET.GetIncomingHeals = function() return 5 end
RET.GetDamageAbsorbs = function() return 7 end
RET.HasSecretValues = function() return false end

function FIRE(event, ...)
    for _, f in ipairs(ALL) do
        if f.__scripts and f.__scripts.OnEvent and f.__isMain then
            T("EVENT " .. event .. " " .. SER({ ... }))
            f.__scripts.OnEvent(f, event, ...)
            return
        end
    end
    error("no main frame")
end
function RUN_TICKERS() for _, fn in ipairs(TICKERS) do fn() end end
function SLASH(cmd) SlashCmdList["CENTERRESOURCES"](cmd) end

-- ---- nameplates: WORLD.plates = list of { token=, unit=<world unit>, forbidden=bool }
PLATES = {}
local function MakePlate(token, forbidden)
    local p = STUB_NEW("plate", "NamePlate_" .. token)
    p.namePlateUnitToken = token
    p.UnitFrame = STUB_NEW("frame", token .. ".UnitFrame")
    p.UnitFrame.AurasFrame = STUB_NEW("frame", token .. ".Auras")
    if forbidden then p.IsForbidden = function() return true end end
    return p
end
function SET_PLATES(list)   -- list of { token, forbidden }; target token mapped by WORLD.targetPlate
    PLATES = {}
    for _, e in ipairs(list) do PLATES[#PLATES + 1] = MakePlate(e[1], e[2]) end
end
C_NamePlate = {
    GetNamePlates = function() local r = {}; for _, p in ipairs(PLATES) do if not (rawget(p, "IsForbidden")) then r[#r + 1] = p end end return r end,
    GetNamePlateForUnit = function(unit)
        for _, p in ipairs(PLATES) do
            if p.namePlateUnitToken == unit or (unit == "target" and p.namePlateUnitToken == WORLD.targetPlate) then return p end
        end
    end,
}

function MARKTRACE() MARK = #TRACE end
function TSINCE() return table.concat(TRACE, "\n", (MARK or 0) + 1) end
