local ADDON, ns = ...

-- The engine's native aura widget (AuraContainer + custom aura buttons) and its helpers.
-- Aura data is SECRET in combat; the engine draws it, we only set up the widgets that show it.
local A = {}
ns.API.Aura = A

-- Create an AuraContainer. Returns ok, frame (call through pcall: ok=false, frame=error text).
function A.CreateContainer(parent)
    return pcall(CreateFrame, "AuraContainer", nil, parent, "CustomAuraContainerTemplate")
end

local auraFonts = {}
-- white = true: a separate font object with white text (the plate's on-icon timers)
local function GetAuraFont(px, white)
    local localPx = math.max(6, math.floor(px + 0.5))
    local name = "CenterResourcesAuraTimer" .. (white and "White" or "") .. localPx
    if not auraFonts[name] then
        local f = CreateFont(name)
        local path = GameFontNormalSmall:GetFont()
        f:SetFont(path, localPx, "OUTLINE")
        if white and f.SetTextColor then f:SetTextColor(1, 1, 1, 1) end
        auraFonts[name] = true
    end
    return name
end

-- Detailed aura timer text, kept to at most 3 characters:
--   60 seconds or under  -> seconds  ("45")
--   up to 99 minutes     -> minutes  ("79m")
--   up to 99 hours       -> hours    ("12h")
--   over 99 hours        -> days     ("5d")
-- The engine's Cooldown countdown numbers accept a NumericFormatter (SetCountdownFormatter).
-- The input is remaining SECONDS. Each breakpoint below applies from its `threshold` upward, and
-- the highest threshold that fits wins. The tiny +0.001 makes the boundary exclusive, so exactly
-- 60s is still "60" and exactly 99m is still "99m".
-- `step` + rounding Up rounds the value up to the next whole unit first; `div` then converts
-- seconds into that unit (60 = minutes, 3600 = hours, 86400 = days).
local MINUTES_FROM = 60 + 0.001            -- over 60 seconds
local HOURS_FROM   = 99 * 60 + 0.001       -- over 99 minutes
local DAYS_FROM    = 99 * 3600 + 0.001     -- over 99 hours

local auraTimeFormatter, auraTimeFormatterTried
local function GetAuraTimeFormatter()
    if auraTimeFormatterTried then return auraTimeFormatter end
    auraTimeFormatterTried = true
    if not (C_StringUtil and C_StringUtil.CreateNumericRuleFormatter) then return nil end
    local up = Enum and Enum.NumericRuleFormatRounding and Enum.NumericRuleFormatRounding.Up or 1
    local ok, f = pcall(function()
        local fmt = C_StringUtil.CreateNumericRuleFormatter()
        fmt:SetBreakpoints({
            { threshold = 0,            step = 1,    rounding = up, format = "%ds" },
            { threshold = MINUTES_FROM, step = 60,   rounding = up, format = "%dm",
              components = { { div = 60 } } },
            { threshold = HOURS_FROM,   step = 3600, rounding = up, format = "%dh",
              components = { { div = 3600 } } },
            { threshold = DAYS_FROM,    step = 86400, rounding = up, format = "%dd",
              components = { { div = 86400 } } },
        })
        return fmt
    end)
    if ok then auraTimeFormatter = f else ns.Print("Aura time formatter failed: " .. tostring(f)) end
    return auraTimeFormatter
end

-- Timer for the nameplate-style auras: the plain number of seconds (no "s"), shown only while at most
-- `limit` seconds remain; above that the text is blank. The remaining time is a SECRET value in combat, so
-- the engine's formatter does the comparison for us (the same mechanism as the detailed formatter above).
-- Cached per limit. Returns nil when the formatter API is missing or refuses every blank format.
local plateFormatters = {}
function A.GetPlateTimeFormatter(limit)
    if plateFormatters[limit] ~= nil then return plateFormatters[limit] or nil end
    plateFormatters[limit] = false
    if not (C_StringUtil and C_StringUtil.CreateNumericRuleFormatter) then return nil end
    local up = Enum and Enum.NumericRuleFormatRounding and Enum.NumericRuleFormatRounding.Up or 1
    local lastErr
    -- the text shown above the limit has to be "nothing"; try an empty string first, then a space
    for _, blank in ipairs({ "", " " }) do
        local ok, f = pcall(function()
            local fmt = C_StringUtil.CreateNumericRuleFormatter()
            fmt:SetBreakpoints({
                { threshold = 0,              step = 1, rounding = up, format = "%d" },
                { threshold = limit + 0.001,  step = 1, rounding = up, format = blank },
            })
            return fmt
        end)
        if ok then plateFormatters[limit] = f; return f end
        lastErr = f
    end
    ns.Print("Plate aura time formatter failed: " .. tostring(lastErr))
    return nil
end

-- set (all optional):
--   timerPx, countPx   font sizes
--   timerOnButton      true = the timer number is drawn ON the icon (centred) instead of above it
--   timerWhite         true = white timer text
--   timerLimit         seconds; with timerOnButton, the number only shows when this many seconds or fewer remain
function A.InitButton(button, harmful, set, block)
    button._crUnit = block and block.unit or button._crUnit
    button._crFilter = harmful and "HARMFUL" or "HELPFUL"

    if button._crNativeReady then
        return
    end
    button._crNativeReady = true

    local size = button._crNativeSize or 16
    button:SetSize(size, size)

    local tex = button:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button.Icon = tex
    button.icon = tex

    -- solid (the Target / ToT plates): an opaque black backing behind the icon and full opacity on both, so
    -- nothing behind the plate can show through an icon
    if set and set.solid then
        local back = button:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(0, 0, 0, 1)
        button:SetAlpha(1)
        tex:SetAlpha(1)
    end
    button:SetIcon(tex)

    local cd = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cd:SetAllPoints()
    button.Cooldown = cd
    button:SetDurationCooldown(cd)

    -- Enable cancelling auras.
    if block and block.unit == "player" and not harmful and button.SetCancelAuraButtons then
        pcall(button.SetCancelAuraButtons, button, "RightButtonDown")
    end

    -- No dark radial swipe, no edge line, no finish flash.
    cd:SetDrawSwipe(false)
    cd:SetDrawEdge(false)
    cd:SetDrawBling(false)

    -- Timer text ABOVE the icon. The engine feeds this Cooldown and draws its countdown number
    -- centred on the Cooldown frame. With the swipe off, the frame's size only affects where
    -- the text sits, so move/resize the frame to be a strip sitting on top of the icon.
    local onButton = set and set.timerOnButton
    if onButton then
        -- nameplate style: the number sits centred on the icon itself
        cd:ClearAllPoints()
        cd:SetAllPoints(button)
    else
        local timerH = math.max(8, math.floor((set and set.timerPx or size * 0.5) + 4))
        cd:ClearAllPoints()
        cd:SetPoint("BOTTOMLEFT", button, "TOPLEFT", -4, 1)
        cd:SetPoint("BOTTOMRIGHT", button, "TOPRIGHT", 4, 1)
        cd:SetHeight(timerH)
    end
    cd:SetFrameLevel(button:GetFrameLevel() + 3)
    if cd.EnableMouse then cd:EnableMouse(false) end

    -- Set to true to hide the timer text completely.
    local HIDE_TIMER_TEXT = false
    cd:SetHideCountdownNumbers(HIDE_TIMER_TEXT or (set and (set.timerPx or size) < 7.5) or false)
    if cd.SetCountdownFont then
        pcall(cd.SetCountdownFont, cd, GetAuraFont(set and set.timerPx or size, set and set.timerWhite))
    end
    if cd.SetCountdownFormatter then
        local fmt
        if onButton and set.timerLimit then fmt = A.GetPlateTimeFormatter(set.timerLimit) end
        fmt = fmt or GetAuraTimeFormatter()
        if fmt then pcall(cd.SetCountdownFormatter, cd, fmt) end
    end

    local count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    count:SetPoint("BOTTOMRIGHT", -1, 1)
    if set then
        local font = count:GetFont() or GameFontNormalSmall:GetFont()
        count:SetFont(font, set.countPx or 10, "OUTLINE")
    end
    button.Count = count
    button:SetApplicationCount(count)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetAllPoints()
    border:SetColorTexture(0, 0, 0, 0)
    button.Border = border

    if harmful then
        button:SetDispelTypeTexture(border, {
            showWhenHelpful = false,
            showWhenHarmful = true,
            style = Enum.CustomAuraButtonDispelTypeTextureStyle.Border,
        })
    else
        button:SetDispelTypeTexture(border, {
            showWhenHelpful = true,
            showWhenHarmful = false,
            style = Enum.CustomAuraButtonDispelTypeTextureStyle.Border,
        })
    end
end

function ns.DescribeAuraState()
    local lines = {}
    local function S(v)
        if v == nil then return "nil" end
        if type(v) == "boolean" then return v and "true" or "false" end
        if type(v) == "table" then return "table" end
        if issecretvalue and issecretvalue(v) then return "<secret>" end
        return tostring(v)
    end

    for _, unit in ipairs(ns.UNITS) do
        local b = ns.blocks and ns.blocks[unit]
        local cfg = b and ns.Cfg(unit).auras or nil
        lines[#lines + 1] = "unit=" .. unit .. " enabled=" .. S(cfg and cfg.enabled)
        if not b then
            lines[#lines + 1] = "  no block created"
        else
            local f = b.altAuras
            local anyNative = false
            if type(f) == "table" then
                for _, native in pairs(f) do
                    if native and native.IsShown and native:IsShown() then anyNative = true end
                end
            elseif f and f.IsShown then
                anyNative = f:IsShown()
            end
            lines[#lines + 1] = "  AuraContainer exists=" .. S(f ~= nil) .. " ready=" .. S(b.altAurasReady) .. " visible=" .. S(anyNative)
            if type(f) == "table" then
                lines[#lines + 1] = "  groups=" .. S(next(f) ~= nil)
            end
        end
    end
    return lines
end

-- Does the unit have at least one aura matching filter ("HELPFUL" / "HARMFUL")?
-- true / false when the client answers plainly; nil when it cannot tell (API missing, error, secret answer).
-- Used to place the Target plate's cast bar under the buff row only when there are buffs.
function A.HasAny(unit, filter)
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get then return nil end
    local ok, data = pcall(get, unit, 1, filter)
    if not ok or (issecretvalue and issecretvalue(data)) then return nil end
    return data ~= nil
end
