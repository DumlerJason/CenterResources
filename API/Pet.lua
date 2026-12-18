local ADDON, ns = ...

-- Pet happiness (WoW Forever: three states, exact value is restricted).
local P = {}
ns.API.Pet = P
local Plain = ns.API.Plain

local HAPPY_TEX = "Interface\\PetPaperDollFrame\\UI-PetHappiness"
P.TEXTURE = HAPPY_TEX
local happyTexOK

-- Is Blizzard's happiness face texture available on this client?
function P.IconUsable()
    if happyTexOK == nil then
        happyTexOK = true
        if GetFileIDFromPath then
            local ok, id = pcall(function()
                return GetFileIDFromPath(HAPPY_TEX) or GetFileIDFromPath(HAPPY_TEX .. ".blp")
            end)
            if ok and not id then happyTexOK = false end
        end
    end
    return happyTexOK
end

-- WoW Forever has no global GetPetHappiness; it is C_PetInfo.GetPetHappiness().
-- (The classic global is kept as a fallback for other clients.)
local function CallHappiness()
    local fn = (C_PetInfo and C_PetInfo.GetPetHappiness) or GetPetHappiness
    if not fn then return nil end
    local a, b, c = fn()
    if a == nil then a, b, c = fn("pet") end -- some builds want the unit token
    return a, b, c
end

-- The read and every comparison, in one function made once (called through pcall).
local function ReadHappinessChecked()
    local a, b, c = CallHappiness()
    if Plain(a) and a >= 1 and a <= 3 then
        return a, Plain(b) and b or nil, Plain(c) and c or nil
    end
end

-- Returns state (1-3), damage %, loyalty rate; or nil when unavailable.
function P.Read()
    if not UnitExists("pet") then return nil end
    local ok, h, dmg, loy = pcall(ReadHappinessChecked)
    if ok then return h, dmg, loy end
    return nil
end

-- For /cr pet: shows exactly what the client reports so problems are easy to diagnose.
function ns.DescribeHappiness()
    local lines = {}
    local function S(v)
        if issecretvalue and issecretvalue(v) then return "<secret>" end
        return tostring(v)
    end
    local function Try(label, fn, ...)
        if not fn then
            lines[#lines + 1] = label .. ": does not exist"
            return
        end
        local ok, a, b, c = pcall(fn, ...)
        lines[#lines + 1] = label .. " -> ok=" .. S(ok) .. "  " .. S(a) .. ", " .. S(b) .. ", " .. S(c)
    end
    Try("C_PetInfo.GetPetHappiness()", C_PetInfo and C_PetInfo.GetPetHappiness)
    Try("GetPetHappiness() (classic global)", GetPetHappiness)
    lines[#lines + 1] = "pet exists: " .. S(UnitExists("pet")) ..
        "   icon texture usable: " .. S(P.IconUsable()) ..
        "   setting: " .. S(ns.Cfg("pet").happiness)
    local h, dmg, loy = P.Read()
    lines[#lines + 1] = "addon reads: state=" .. S(h) .. " damage=" .. S(dmg) .. " loyalty=" .. S(loy)
    return lines
end
