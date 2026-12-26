local ADDON, ns = ...

------------------------------------------------------------
-- Addon-wide namespace layout (see PROJECT_NOTES.txt, section 3)
--   ns.API    thin wrappers over WoW / client APIs. ONLY files in API/ call game-data globals.
--   ns.Logic  decisions made from API values (colours, status flags, glow state). No widgets.
--   ns.Style  constants for artwork, colours and sizes (Style.lua).
--   Frames/   widgets: creating, laying out and updating unit frames.
------------------------------------------------------------
ns.API   = {}
ns.Logic = {}
ns.Style = {}

-- The frames the addon builds, and the table that holds them (ns.blocks[unit]).
ns.blocks = {}
ns.UNITS = { "player", "target", "targettarget", "pet", "focus" }
-- Names shown on the unlock overlay (anything not listed is just the capitalised unit token).
ns.UNIT_LABELS = { targettarget = "Target of Target" }

ns.TEX  = "Interface\\AddOns\\" .. ADDON .. "\\Textures2\\"   -- 2.21.0: the new artwork (Textures\ is no longer read)
ns.FLAT = "Interface\\Buttons\\WHITE8X8"

ns.DEFAULTS = {
    layouts    = {},   -- [editModeLayoutName][unit] = full per-frame settings
    layoutPos  = {},   -- legacy (v2.1 positions), only read once to migrate
    lastLayout = "",
    general = {
        locked           = true,
        healthColor      = "green",   -- green | class
        barStyle         = "smooth",  -- smooth (Textures2\Bar.tga) | flat
        textMode         = "percent", -- percent | value | both | none
        showRing         = true,
        idleAlpha        = 0.5,       -- player frame, out of combat
        combatAlpha      = 1,         -- player frame, in combat
        secondaryEnabled = true,
        secondarySize    = 12,
        hideAuraBars     = false,     -- hide Blizzard's own buff/debuff bars
        combatText       = true,      -- floating numbers beside the big nameplates; the engine's world numbers off
    },
    fctCVars = {},   -- the values the engine's combat text CVars had, to put back when combatText is turned off
    -- Nameplate list panel: every available nameplate (name + level) in three columns.
    -- Its position / scale are per Edit Mode layout, in units.plates below.
    nameplates = {
        enabled   = false,   -- Options > General, or /cr plates on|off
        maxRows   = 10,      -- names per column; more show as "+N more"
        colWidth  = 150,
        fontSize  = 12,
    },
    -- These are the TEMPLATE for a layout that has no settings yet (and the migration source).
    units = {
        player = { enabled = true, hideDefault = false, auras = { enabled = true, altMethod = false, maxCount = 10, sizeRatio = 0.4, spacing = 2, timerScale = 0.5, countScale = 0.4 }, scale = 1,   portraitSize = 64, barLength = 190, barHeight = 18,
                   showName = false, showIcons = true, mirror = false, pos = { x = 0,    y = -190 } },
        target = { enabled = true, hideDefault = false, auras = { enabled = true, altMethod = false, maxCount = 10, sizeRatio = 0.4, spacing = 2, timerScale = 0.5, countScale = 0.4 }, scale = 1,   portraitSize = 56, barLength = 170, barHeight = 16,
                   showName = true,  showIcons = true, mirror = true,  castbar = true, pos = { x = 0,    y = 200  } },
        pet    = { enabled = true, happiness = "auto", hideDefault = false, auras = { enabled = true, altMethod = false, maxCount = 10, sizeRatio = 0.4, spacing = 2, timerScale = 0.9, countScale = 0.4 }, scale = 0.5, portraitSize = 40, barLength = 120, barHeight = 12,
                   showName = false, showIcons = true, mirror = false, pos = { x = -440, y = -190 } },
        targettarget = { enabled = true, hideDefault = false, auras = { enabled = true, altMethod = false, maxCount = 10, sizeRatio = 0.4, spacing = 2, timerScale = 0.5, countScale = 0.4 }, scale = 0.9, portraitSize = 40, barLength = 120, barHeight = 12,
                   showName = true,  showIcons = true, mirror = true,  pos = { x = 440,  y = 200  } },
        plates = { scale = 1, pos = { x = 0, y = 340 } },   -- the nameplate list panel (not a unit frame)
        -- Target of Target nameplate: pos = offset (px) of its right edge from the LEFT edge of the target's nameplate
        totplate = { enabled = true, scale = 1, pos = { x = -6, y = 0 } },
        -- Minimal plates for every other unit: pos = offset (px) from the centre of the engine's plate
        otherplates = { enabled = true, hideDefault = true, matchAlpha = true, rangeFade = true, scale = 1, pos = { x = 0, y = 0 } },
        -- Target nameplate: pos = offset (px) from the centre of the engine's target plate. The plate is centred on it
        -- alone, or - when the target has a target - the Target + ToT plates are centred on it as a pair.
        targetplate = { enabled = true, hideDefault = true, castbar = true, scale = 1, pos = { x = 0, y = 0 } },
        focus  = { enabled = true, hideDefault = false, auras = { enabled = true, altMethod = false, maxCount = 10, sizeRatio = 0.4, spacing = 2, timerScale = 0.5, countScale = 0.4 }, scale = 0.9, portraitSize = 40, barLength = 120, barHeight = 12,
                   showName = true,  showIcons = true, mirror = true,  pos = { x = 440,  y = -190 } },
    },
}

-- Fill in anything missing (or of the wrong type) without touching valid saved values.
function ns.CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            ns.CopyDefaults(v, dst[k])
        elseif type(dst[k]) ~= type(v) then
            dst[k] = v
        end
    end
end

function ns.Print(msg)
    print("|cff33ccffCenterResources:|r " .. tostring(msg))
end

-- Run something, record any error instead of spamming the player.
function ns.Safe(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        local msg = tostring(err)
        local stack = debugstack and debugstack(2) or ""
        local file, line = stack:match("([%w%._/\\%-]+%.lua):(%d+)")
        if not file then
            local info = debug and debug.getinfo and debug.getinfo(2, "Sl")
            if info and info.short_src and info.currentline then
                file, line = info.short_src, info.currentline
            end
        end
        if file and line then
            msg = file .. ":" .. tostring(line) .. ": " .. msg
        end
        ns.lastError = msg
        ns.errorCount = (ns.errorCount or 0) + 1
        if ns.errorCount == 1 then
            ns.Print("an error was caught and hidden. Type /cr errors to see it.")
        end
    end
    return ok
end

------------------------------------------------------------
-- Edit Mode layout awareness
-- Positions are stored per Edit Mode layout (by layout name).
-- (Reading the active layout name from the client lives in API/EditMode.lua.)
------------------------------------------------------------
-- Returns true if the active layout changed.
function ns.UpdateLayoutKey()
    local key = ns.API.EditMode.LayoutName() or ns.layoutKey or "default"
    if key ~= ns.layoutKey then
        ns.prevLayoutKey = ns.layoutKey
        ns.layoutKey = key
        if ns.DB then ns.DB.lastLayout = key end
        return true
    end
    return false
end

local function DeepCopy(t)
    local out = {}
    for k, v in pairs(t) do
        out[k] = (type(v) == "table") and DeepCopy(v) or v
    end
    return out
end

local checked = setmetatable({}, { __mode = "k" })

-- Per-frame settings for a unit in the ACTIVE Edit Mode layout (position, size, hide-default,
-- aura options, ...). A layout seen for the first time starts as a copy of the previous
-- layout's settings (or, for data saved by v2.1, of the old global settings + its position).
function ns.Cfg(unit)
    local DB = ns.DB
    local key = ns.layoutKey or "default"
    local layout = DB.layouts[key]
    if not layout then layout = {}; DB.layouts[key] = layout end
    local c = layout[unit]
    if not c then
        local legacy = DB.layoutPos and DB.layoutPos[key] and DB.layoutPos[key][unit]
        local prev = ns.prevLayoutKey and DB.layouts[ns.prevLayoutKey] and DB.layouts[ns.prevLayoutKey][unit]
        if legacy then
            c = DeepCopy(DB.units[unit])
            c.pos = { x = legacy.x, y = legacy.y }
        else
            c = DeepCopy(prev or DB.units[unit])
        end
        layout[unit] = c
    end
    if not checked[c] then
        checked[c] = true
        ns.CopyDefaults(ns.DEFAULTS.units[unit], c) -- pick up options added in newer versions
    end
    return c
end

function ns.GetPos(unit)
    return ns.Cfg(unit).pos
end
