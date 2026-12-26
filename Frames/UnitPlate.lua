local ADDON, ns = ...

-- Generic custom NAMEPLATE, used by the Target of Target plate (Frames/TotPlate.lua) and the Target plate
-- (Frames/TargetPlate.lua). ns.NewUnitPlate(def) builds one; the look is shared (ns.Style.PLATE):
--
--   normal (not mirrored)                         mirrored
--   [debuff row, grows right]                     [debuff row, grows left]
--   [portrait] [health bar    ]                   [health bar    ] [portrait]
--   [level pip][power bar     ]                   [power bar     ][level pip ]
--   (elite pip, when the unit is a gold / silver elite: the size of the level pip, just ABOVE the portrait)
--              [   name       ]                   [   name       ]
--              [buff row, grows right]            [buff row, grows left]
--
-- The level pip is the small badge centred under the portrait. Bars fill AWAY from the portrait (the unit frames'
-- convention), so the mirrored plate uses reverse fill. Auras are two engine AuraContainers (debuffs above the
-- health bar, buffs under the name) with the nameplate timer style (white number on the icon, last 15 seconds).
--
-- def = {
--   key        = "totplate"          config key: ns.Cfg(key) = { enabled, scale, pos = {x,y}, hideDefault? }
--   unit       = "targettarget"      unit token the plate shows
--   frameName  = "CenterResourcesTotPlate"
--   label      = "Target of Target plate"
--   mirrored   = false
--   selfPoint, anchorPoint = "RIGHT", "LEFT"   our root's point is placed on the anchor frame's point (+ offset)
--   getAnchor  = function() return frame|nil end   what we hang on (nil = hide)
--   getShift   = function() return number end      optional extra x offset (px) added to cfg.pos.x, e.g. to keep a
--                                                  group of plates centred; may change from one update to the next
--   hidesEngine = true               the anchor is the ENGINE plate and cfg.hideDefault hides it
--   dirtyEvents = { PLAYER_TARGET_CHANGED = true, ... }   events after which the aura rows are rebuilt
--   frameLevel = number               Z order inside the BACKGROUND strata (Style.PLATE.levelTarget / levelTot)
--   castbar    = "castbar"          optional: build a cast bar for the unit (Frames/CastBar.lua), shown while
--                                    ns.Cfg(key)[castbar] is true. It sits under the buff row, or directly under the
--                                    name while the unit has no buffs.
-- }
-- Everything is created lazily, and every update is safe to call at any time.
local API, Logic = ns.API, ns.Logic
local U, NP, Pw = API.Unit, API.NamePlate, API.Power
local T, CAST = ns.Style.PLATE, ns.Style.CAST
local BAR = ns.Style.BAR
local W = ns.Widgets

-- Plate geometry (px, before the plate's scale). The portrait frame is T.portraitSize (the ring's diameter) at the
-- plate's near edge; the portrait artwork sticks out `margin` beyond it, and the bars' outer (border) edge is `gap`
-- outside the artwork. The bars (Border2) extend BAR.padX / BAR.padY outside their fill.
--   x: [portrait D][margin + gap][padX][ fill barW ][padX]
--   y: [padY][ health fill barH ][padY] T.gap [padY][ power fill powerH ][padY]
local metrics      -- built once: the constants never change while playing, and P.Width runs from the 0.1s ticker
local function Metrics()
    if not metrics then
        local _, gap, margin = W.PortraitMetrics(T.portraitSize)
        local inset = margin + gap
        metrics = {
            inset  = inset,
            width  = T.portraitSize + inset + 2 * BAR.padX + T.barW,
            height = T.barH + T.powerH + T.gap + 4 * BAR.padY,
        }
    end
    return metrics
end

local plates = {}              -- every plate, in creation order (the Target plate must be updated before ToT)
ns.UnitPlates = plates

------------------------------------------------------------
-- The engine's target plate (shared)
------------------------------------------------------------
-- /cr totplate force | /cr targetplate force : skip the usability check (to test the anchoring). Not saved.
local forceUse = false

function ns.EngineTargetPlate()
    local ok, plate = pcall(NP.ForUnit, "target")
    if not (ok and plate) then return nil end
    if forceUse or NP.IsDrawn(plate) then return plate end
    return nil
end

-- Hiding the engine's own plate: alpha 0 on its UnitFrame (or, without one, on its children) plus a SetAlpha hook that
-- keeps it at 0 - the same method as Frames/Blizzard.lua, without the hit-rect change (the plate stays clickable).
-- Plates are pooled, so whatever we hide is restored as soon as it is not ours any more.
local held, hooked = {}, {}
local desired = {}                                -- the alpha the ENGINE wanted for a frame we hold at 0
local settingAlpha = false
local alphaListener                               -- function(frame): the engine changed a held frame's alpha

-- The minimal plates follow the engine plate's fade (distance, occlusion...): they register here.
function ns.SetEngineAlphaListener(fn) alphaListener = fn end

-- The alpha the engine wants for this plate's (hidden) UnitFrame, or nil when unknown.
function ns.EngineDesiredAlpha(plate)
    local uf = plate and plate.UnitFrame
    return uf and desired[uf] or nil
end

local function Hold(f)
    if not hooked[f] then
        hooked[f] = true
        hooksecurefunc(f, "SetAlpha", function(self, a)
            if held[self] and not settingAlpha then
                if a ~= 0 then
                    desired[self] = a             -- remember what the engine wanted, then keep the frame invisible
                    settingAlpha = true
                    self:SetAlpha(0)
                    settingAlpha = false
                end
                if alphaListener then alphaListener(self) end
            end
        end)
    end
    if not held[f] then
        local cur = f:GetAlpha()
        if type(cur) == "number" and cur > 0 then desired[f] = cur end
    end
    held[f] = (held[f] or 0) + 1                  -- reference count: several owners may hold the same frame
    settingAlpha = true
    f:SetAlpha(0)
    settingAlpha = false
end

local function Release(f)
    local n = (held[f] or 0) - 1
    if n > 0 then held[f] = n return end          -- somebody else still wants it hidden
    held[f] = nil
    local a = desired[f] or 1
    desired[f] = nil
    f:SetAlpha(a)                                 -- back to what the engine wanted (not a flat 1)
end

local function EngineFrames(plate)
    local list = {}
    local uf = plate.UnitFrame
    if uf then
        list[1] = uf
    elseif plate.GetChildren then
        for _, child in ipairs({ plate:GetChildren() }) do list[#list + 1] = child end
    end
    return list
end

-- For the minimal plates (Frames/OtherPlates.lua): hide / restore ANY engine plate. Hold returns the list of frames
-- it is holding; give that list back to Release.
function ns.HoldEnginePlate(plate)
    local list = {}
    for _, f in ipairs(EngineFrames(plate)) do
        if pcall(Hold, f) then list[#list + 1] = f end
    end
    return list
end

function ns.ReleaseEnginePlate(list)
    for _, f in ipairs(list or {}) do pcall(Release, f) end
end

------------------------------------------------------------
-- Factory
------------------------------------------------------------
function ns.NewUnitPlate(def)
    local P = { def = def }
    local UNIT = def.unit
    local mirrored = def.mirrored and true or false

    local root, health, power, pip, level, portrait, ring, nameText, overlay, castbar, castEntry, elite
    local state = { shown = false, auraDirty = false, ticks = 0 }
    local engine = { owner = nil, frames = {} }
    local rows = {
        debuffs = { filter = "HARMFUL" },
        buffs   = { filter = "HELPFUL" },
    }
    local ROW_ORDER = { "debuffs", "buffs" }
    local pb = { unit = UNIT }          -- stand-in "block" so ns.UpdatePortrait can be reused (needs .unit, .portrait)

    --------------------------------------------------------
    -- Build
    --------------------------------------------------------
    local function Build()
        local D = T.portraitSize
        local PB = T.pipSize
        local PC = W.ElitePipCanvas(PB)                                -- the elite pip's artwork canvas (sized from its icon, 2.21.1)
        local near, far = mirrored and "RIGHT" or "LEFT", mirrored and "LEFT" or "RIGHT"   -- portrait side / bar side

        root = CreateFrame("Frame", def.frameName, UIParent)
        root:SetFrameStrata(T.strata)
        root:SetFrameLevel(def.frameLevel or T.levelGeneric)    -- set BEFORE the children are made: they follow it
        local M = Metrics()
        local PX, PY = BAR.padX, BAR.padY
        root:SetSize(M.width, M.height)
        root:EnableMouse(false)
        root:Hide()
        local lvl = root:GetFrameLevel()

        health = W.MakeBar(root, 2)
        W.SetBarLevel(health, lvl + 1)
        health:SetSize(T.barW, T.barH)
        health:SetPoint("TOP" .. far, root, "TOP" .. far, mirrored and PX or -PX, -PY)
        health:SetReverseFill(mirrored)            -- fills away from the portrait
        health.text:Hide()

        power = W.MakeBar(root, 2)
        W.SetBarLevel(power, lvl + 1)
        power:SetSize(T.barW, T.powerH)
        power:SetPoint("TOP" .. far, health, "BOTTOM" .. far, 0, -(2 * PY + T.gap))     -- border + gap + border
        power:SetReverseFill(mirrored)
        power.text:Hide()

        -- portrait (round, masked, ring) on the near side, vertically centred on the bars; same layers as Block.lua
        local pf = CreateFrame("Frame", nil, root)
        pf:SetSize(D, D)
        pf:SetPoint(near, root, near, 0, 0)
        pf:SetFrameLevel(lvl + 3)
        local parts = W.MakePortrait(pf)                                -- background, masked portrait, ring (as Block.lua)
        local canvas = W.LayoutPortrait(parts, pf, D)
        portrait, ring = parts.portrait, parts.ring
        pb.portrait = portrait

        -- level pip: a 2:1 rectangle docked on the portrait's SOUTH point (its north edge touches it)
        local icons = CreateFrame("Frame", nil, root)
        icons:SetAllPoints(root)
        icons:SetFrameLevel(lvl + 6)
        pip = W.MakeLevelPip(icons)
        W.SizeLevelPip(pip, PB)
        W.DockLevelPip(pip, pf, ns.Style.PORTRAIT.slots.level, canvas)
        level = W.MakeText(icons, T.levelFont)
        level:SetDrawLayer("OVERLAY", 3)
        level:SetPoint("CENTER", pip, "CENTER", 0, 0)

        -- elite pip (2.18.0): a round pip the size of the level pip's height, docked on the portrait's NORTH point
        elite = W.MakeElitePip(icons)
        local ex, ey = W.DockRound("N", canvas, PC)
        W.PlaceElitePip(elite, PC, pf, "CENTER", ex, ey)

        -- name under the bars (anchored to the power bar so it does not move when the power bar hides)
        -- on the icons frame (above the bars): with a negative PLATE.nameGap the power bar's artwork reaches the name row
        nameText = W.MakeText(icons, T.nameFont)
        nameText:SetPoint("TOP", power, "BOTTOM", 0, -(PY + T.nameGap))
        nameText:SetWidth(T.barW)
        nameText:SetJustifyH("CENTER")
        if nameText.SetWordWrap then nameText:SetWordWrap(false) end
        nameText:SetHeight(T.nameFont + 2)     -- fixed height: the buff row below it must not move

        -- aura row anchors: the bottom corner of each row on the PORTRAIT side of the bars
        --   debuffs: just above the health bar        buffs: under the name (the timer is on the icon: buffGap is spacing)
        for _, key in ipairs(ROW_ORDER) do
            local h = CreateFrame("Frame", nil, root)
            h:SetSize(1, 1)
            h:SetFrameLevel(lvl + 2)
            rows[key].holder = h
        end
        -- the rows start at the portrait-side end of the bars' OUTER border edge
        local corner = "BOTTOM" .. near
        local nx = mirrored and PX or -PX
        rows.debuffs.holder:SetPoint(corner, health, "TOP" .. near, nx, PY + T.auraLift)
        rows.buffs.holder:SetPoint(corner, nameText, corner, nx, -(T.buffGap + T.auraSize))

        -- cast bar (optional): as wide as the bars; placed by PlaceCast each time a cast starts / the buffs change
        if def.castbar then
            castbar = ns.NewCastBar(root, CAST.plateH, CAST.plateFont)
            W.SetBarLevel(castbar, lvl + 1)
            castEntry = ns.RegisterCastBar({
                unit = UNIT, bar = castbar, label = def.label,
                enabled = function() return ns.Cfg(def.key)[def.castbar] and true or false end,
                place = function() P.PlaceCast() end,
            })
            P.PlaceCast()
        end

        -- unlock preview overlay (same look as the unit frames')
        overlay = CreateFrame("Frame", nil, root)
        overlay:SetAllPoints(root)
        overlay:SetFrameLevel(lvl + 8)
        local ot = overlay:CreateTexture(nil, "BACKGROUND")
        ot:SetAllPoints()
        ot:SetColorTexture(0.2, 1, 0.2, 0.18)
        overlay.label = W.MakeText(overlay, 9)
        overlay.label:SetPoint("BOTTOM", overlay, "TOP", 0, 2)
        overlay.label:SetText(def.label)
        overlay:Hide()
    end

    --------------------------------------------------------
    -- Data
    --------------------------------------------------------
    -- Bars: refreshed by the 0.1s ticker.
    function P.UpdateData(exists)
        if not root then return end
        if exists == nil then exists = U.Exists(UNIT) end
        if not exists then                       -- unlock preview: empty bars
            W.SetBarValue(health, 0, 1)
            power:Hide()
            return
        end

        health:SetStatusBarColor(Logic.PlateHealthColor(UNIT))
        local cur, max = API.Health.Read(UNIT)
        W.SetBarValue(health, cur, max)

        if Pw.HasPower(UNIT) then
            power:Show()
            local pType, token, pcur, pmax = Pw.Read(UNIT)
            W.SetBarValue(power, pcur, pmax)
            local c = Pw.BarColor(pType, token)
            if c then power:SetStatusBarColor(c.r, c.g, c.b) else power:SetStatusBarColor(0.5, 0.5, 0.5) end
        else
            power:Hide()
        end
    end

    -- Portrait, ring, name, level pip: refreshed when the unit changes and about once a second
    -- (setting a portrait texture every 0.1s would be wasteful).
    function P.UpdateInfo(exists)
        if not root then return end
        if exists == nil then exists = U.Exists(UNIT) end
        ring:SetShown(ns.DB.general.showRing)
        if not exists then                       -- unlock preview: portrait of the player, placeholder name, no pip
            ns.Safe(ns.UpdatePortrait, pb)
            ring:SetVertexColor(0.8, 0.8, 0.8)
            nameText:SetText("Name")
            nameText:SetTextColor(0.6, 0.6, 0.6)
            W.ShowBadge(pip, false)
            level:SetText("")
            W.SetElitePip(elite, nil)
            return
        end

        ns.Safe(ns.UpdatePortrait, pb)
        if ns.DB.general.showRing then ring:SetVertexColor(Logic.RingColor(UNIT)) end

        pcall(nameText.SetText, nameText, API.Unit.Name(UNIT))          -- the name may be a secret value
        nameText:SetTextColor(1, 1, 1)

        W.ShowBadge(pip, true)
        level:Show()
        pcall(level.SetText, level, Logic.PlateLevel(UNIT))             -- a secret level goes straight into SetText
        level:SetTextColor(Logic.LevelColor(UNIT))
        W.SetElitePip(elite, Logic.EliteKind(UNIT))
    end

    --------------------------------------------------------
    -- Auras (two engine AuraContainers; rows start next to the portrait and grow away from it)
    --------------------------------------------------------
    local function FailAuras(msg)
        state.auraFailed = true
        for _, key in ipairs(ROW_ORDER) do
            local n = rows[key].native
            if n then n:Hide() end
        end
        ns.Print(def.label .. ": " .. msg)
    end

    local function UpdateRow(key)
        local row = rows[key]

        if not row.native then
            local ok, frame = API.Aura.CreateContainer(root)
            if not ok or not frame then
                FailAuras("could not create the " .. key .. " AuraContainer: " .. tostring(frame or "unknown"))
                return
            end
            row.native = frame
            frame._crNativeSize = T.auraSize
            frame:SetFrameLevel(root:GetFrameLevel() + 2)
            frame:Hide()
        end
        local native = row.native

        if not native._crReady then
            -- nameplate-style timer: white number ON the icon, no "s", only in the last auraTimerLimit seconds
            local set = {
                timerPx = T.auraTimerFont, countPx = math.max(7, math.floor(T.auraSize * 0.4)),
                timerOnButton = true, timerWhite = true, timerLimit = T.auraTimerLimit,
                solid = true,        -- opaque black behind each icon, icon + button forced to full opacity
            }
            local ok, err = pcall(function()
                native:AddAuraGroup(key, row.filter, {
                    maxFrameCount = T.auraMax,
                    layout = {
                        elementWidth = T.auraSize, elementHeight = T.auraSize,
                        elementSpacing = T.auraGap, lineSpacing = T.auraGap,
                        groupSpacing = T.auraGap, groupLineSpacing = 0,
                        forceNewLine = false,
                    },
                    initializeFrame = function(button)
                        button._crNativeSize = T.auraSize
                        API.Aura.InitButton(button, key == "debuffs", set, nil)
                    end,
                })
                native:UpdateAllAuras()
            end)
            if not ok then FailAuras(key .. " aura setup failed: " .. tostring(err)) return end
            native._crReady = true
        end

        local ok, err = pcall(function()
            native:ClearAllPoints()
            local corner = mirrored and "BOTTOMRIGHT" or "BOTTOMLEFT"
            native:SetPoint(corner, row.holder, corner, 0, 0)
            -- growing right: the unit frames' right-hand setup (direction 1, 1); growing left: direction 0, 1
            -- (0, not -1, exactly as in Frames/Auras.lua, or the icons drift further left)
            if native.SetFlowLayoutGrowthDirection then
                pcall(native.SetFlowLayoutGrowthDirection, native, mirrored and 0 or 1, 1)
            end
            if native.SetUnit then pcall(native.SetUnit, native, nil) end
            if native.ClearAllAuras then pcall(native.ClearAllAuras, native) end
            native:Hide()
            if native.SetEnabled then native:SetEnabled(true) end
            if native.SetUnit then native:SetUnit(UNIT) end
            if native.UpdateAllAuras then native:UpdateAllAuras() end
            if U.Exists(UNIT) then native:Show() end
        end)
        if not ok then
            native._crReady = false
            FailAuras(key .. " aura update failed: " .. tostring(err))
        end
    end

    -- Cast bar position: under the buff row when the unit has buffs, else directly under the name. When the client
    -- cannot tell (nil: API missing / secret / error) it goes under the buff row, so it never covers a buff.
    -- Measured from the power bar, which the name hangs on (the power bar's anchor stays valid when it is hidden).
    function P.PlaceCast()
        if not castbar then return end
        local buffs = (not state.auraFailed) and ns.CastUnitHasBuffs(UNIT) ~= false
        -- fill to fill: the power bar's bottom border, the name, (the buff row,) the gap, the cast bar's top border
        local dy = BAR.padY + T.nameGap + (T.nameFont + 2) + CAST.plateGap + BAR.padY
        if buffs then dy = dy + T.buffGap + T.auraSize end
        castbar:ClearAllPoints()
        castbar:SetPoint("TOPLEFT", power, "BOTTOMLEFT", 0, -dy)
        castbar:SetPoint("TOPRIGHT", power, "BOTTOMRIGHT", 0, -dy)
        castbar:SetHeight(CAST.plateH)
        castEntry.where = buffs and "under the buff row" or "under the name (no buffs)"
    end

    function P.UpdateAuras()
        if not root or state.auraFailed then return end
        for _, key in ipairs(ROW_ORDER) do
            if state.auraFailed then return end
            UpdateRow(key)
        end
    end

    --------------------------------------------------------
    -- The engine's own plate (only for plates that replace it)
    --------------------------------------------------------
    local function SyncEngine(plate)
        if plate == engine.owner then
            if plate and #engine.frames == 0 then          -- its UnitFrame did not exist yet: look again
                for _, f in ipairs(EngineFrames(plate)) do
                    if pcall(Hold, f) then engine.frames[#engine.frames + 1] = f end
                end
            end
            return
        end
        for _, f in ipairs(engine.frames) do pcall(Release, f) end
        engine.owner, engine.frames = plate, {}
        if plate then
            for _, f in ipairs(EngineFrames(plate)) do
                if pcall(Hold, f) then engine.frames[#engine.frames + 1] = f end
            end
        end
    end

    --------------------------------------------------------
    -- Visibility, anchoring
    --------------------------------------------------------
    local function Hide()
        if state.shown then
            root:Hide()
            state.shown, state.anchor, state.exists = false, nil, nil
        end
    end

    function P.IsShown() return state.shown end
    function P.GetRoot() return root end

    -- Would this plate be showing right now (given a usable target plate)? Used to centre the Target + ToT pair.
    function P.WouldShow()
        local c = ns.Cfg(def.key)
        return c.enabled and (U.Exists(UNIT) or not ns.DB.general.locked) and true or false
    end
    -- Width of this plate on screen (px, UIParent units) = root width x its scale
    function P.Width() return Metrics().width * ns.Cfg(def.key).scale end

    -- force = re-anchor even if nothing changed (options changed, layout changed)
    function P.Update(force)
        if not root then Build() end
        local c = ns.Cfg(def.key)
        local unlocked = not ns.DB.general.locked

        local anchor = c.enabled and def.getAnchor() or nil
        local exists = anchor and U.Exists(UNIT) and true or false
        local visible = anchor and (exists or unlocked)
        if def.hidesEngine then SyncEngine(visible and c.hideDefault and anchor or nil) end
        if not visible then Hide() return end

        local shift = def.getShift and def.getShift() or 0
        if force or anchor ~= state.anchor or c.scale ~= state.scale or c.pos.x ~= state.x or c.pos.y ~= state.y
            or shift ~= state.shift then
            root:SetScale(c.scale)
            root:ClearAllPoints()
            root:SetPoint(def.selfPoint, anchor, def.anchorPoint, (c.pos.x + shift) / c.scale, c.pos.y / c.scale)
            state.scale, state.x, state.y, state.shift = c.scale, c.pos.x, c.pos.y, shift
        end

        local path = W.BarPath()
        if path ~= state.path then
            W.SetBarTexture(health, path)
            W.SetBarTexture(power, path)
            state.path = path
        end

        overlay:SetShown(unlocked)
        local changed = (not state.shown) or anchor ~= state.anchor or exists ~= state.exists or state.auraDirty
        if not state.shown then root:Show(); state.shown = true end
        state.anchor, state.exists = anchor, exists

        P.UpdateData(exists)
        if changed then
            state.auraDirty = false
            P.UpdateInfo(exists)
            P.UpdateAuras()
        end
    end

    -- Called by the 0.1s ticker (Tickers.lua): re-checks the anchor, refreshes the bars, and about once a second
    -- refreshes the portrait / name / level and nudges the aura containers (cheap; no teardown).
    function P.Tick()
        if not root then return end
        P.Update()
        state.ticks = state.ticks + 1
        if state.ticks % 10 == 0 and state.shown then
            P.UpdateInfo()
            for _, key in ipairs(ROW_ORDER) do
                local n = rows[key].native
                if n and n._crReady and n.UpdateAllAuras then pcall(n.UpdateAllAuras, n) end
            end
        end
    end

    function P.MarkAurasDirty() state.auraDirty = true end

    -- (used by DevTools/smoke_test.py)
    function P.Frames() return root, overlay, rows.debuffs.native, rows.buffs.native end

    --------------------------------------------------------
    -- /cr totplate, /cr targetplate : why the plate is (not) showing
    --------------------------------------------------------
    function P.Describe()
        local function S(v) if API.IsSecret(v) then return "<secret>" end return tostring(v) end
        local c = ns.Cfg(def.key)
        local out = {}
        out[#out + 1] = def.label .. ": " .. (c.enabled and "ON" or "OFF") .. " | offset " .. c.pos.x .. "," .. c.pos.y
            .. " | scale " .. c.scale .. " | " .. (ns.DB.general.locked and "locked" or "UNLOCKED (preview)")
        out[#out + 1] = "  x shift for centring the pair: " .. tostring(def.getShift and def.getShift() or 0)
        out[#out + 1] = "  target exists: " .. S(U.Exists("target")) .. " | " .. UNIT .. " exists: " .. S(U.Exists(UNIT))
        local ok, plate = pcall(NP.ForUnit, "target")
        if not ok or not plate then
            out[#out + 1] = "  no nameplate for the target (are enemy/friendly nameplates on in the game options?)"
        else
            local token = NP.UnitToken(plate)
            local okS, shown = pcall(plate.IsShown, plate)
            local okC, cx, cy = pcall(plate.GetCenter, plate)
            local okW, w, h = pcall(plate.GetSize, plate)
            local okSc, sc = pcall(plate.GetEffectiveScale, plate)
            local okD, why = NP.IsDrawn(plate)
            out[#out + 1] = "  engine target plate: token " .. tostring(token) .. " | forbidden " .. tostring(NP.IsForbidden(plate))
                .. " | shown " .. S(okS and shown) .. " | behind camera " .. tostring(NP.IsBehindCamera(token))
            out[#out + 1] = "  plate geometry: center " .. S(okC and cx) .. "," .. S(okC and cy) .. " | size " .. S(okW and w) .. "x" .. S(okW and h)
                .. " | effective scale " .. S(okSc and sc)
            out[#out + 1] = "  usable " .. tostring(okD) .. " (" .. tostring(why) .. ")" .. (forceUse and " | FORCE ON (check skipped)" or "")
            out[#out + 1] = "  C_NamePlateManager.IsNamePlateUnitBehindCamera exists: "
                .. tostring(C_NamePlateManager and C_NamePlateManager.IsNamePlateUnitBehindCamera ~= nil or false)
            if def.hidesEngine then
                out[#out + 1] = "  hide the default plate: " .. tostring(c.hideDefault) .. " | has UnitFrame: " .. tostring(plate.UnitFrame ~= nil)
                    .. " | frames we are holding at alpha 0: " .. #engine.frames
            end
        end
        local function RowState(key)
            local n = rows[key].native
            return key .. " " .. (n and (n._crReady and "ready" or "created") or "not created yet")
        end
        out[#out + 1] = "  our frame shown: " .. tostring(state.shown) .. " | aura containers: "
            .. (state.auraFailed and "FAILED" or (RowState("debuffs") .. ", " .. RowState("buffs")))
        return out
    end

    plates[#plates + 1] = P
    return P
end

function ns.SetPlateForce(v)
    forceUse = v and true or false
    ns.UpdateUnitPlates(true)
end

------------------------------------------------------------
-- All plates: one update path, one event frame, one ticker entry point
------------------------------------------------------------
function ns.UpdateUnitPlates(force)
    for _, P in ipairs(plates) do ns.Safe(P.Update, force) end
    if ns.EvaluateOtherPlates then ns.Safe(ns.EvaluateOtherPlates, force) end     -- after the big plates
end

function ns.UnitPlatesTick()
    for _, P in ipairs(plates) do ns.Safe(P.Tick) end
    if ns.OtherPlatesTick then ns.Safe(ns.OtherPlatesTick) end
end

-- Events: update once, on the next frame.
local pending = false
function ns.RequestUnitPlates()
    if pending then return end
    pending = true
    C_Timer.After(0, function()
        pending = false
        ns.UpdateUnitPlates()
    end)
end

function ns.OnUnitPlateEvent(event, unit)
    if event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
        if type(unit) == "string" and unit:find("^nameplate") then ns.RequestUnitPlates() end
        return
    end
    for _, P in ipairs(plates) do                      -- the unit changed: rebuild the aura rows of the plates it affects
        if P.def.dirtyEvents and P.def.dirtyEvents[event] then P.MarkAurasDirty() end
    end
    ns.RequestUnitPlates()
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
pcall(ev.RegisterUnitEvent, ev, "UNIT_TARGET", "target")
ev:SetScript("OnEvent", function(_, event, unit) ns.Safe(ns.OnUnitPlateEvent, event, unit) end)
