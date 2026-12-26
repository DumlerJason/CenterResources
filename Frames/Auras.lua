local ADDON, ns = ...

-- Buffs / debuffs: positions the aura rows and drives the engine's native AuraContainers.
-- Debuffs over the health bar, buffs over the power bar. The engine draws the icons, timers and
-- tooltips (aura data is secret in combat); the widget setup itself is in API/Aura.lua.
local API = ns.API

-- Sizes scale with the portrait size, so smaller frames (pet, focus, target of target) get smaller icons.
function ns.LayoutAuras(b, D, healthOnLeft)
    local a = ns.Cfg(b.unit).auras
    local PX, PY = ns.Style.BAR.padX, ns.Style.BAR.padY      -- the rows sit above the bar's border, from its portrait-side end
    local size = math.max(8, math.floor(D * a.sizeRatio + 0.5))

    -- lock timer font to 50% and counter font to 40% of size
    local timerPx = size * 0.4 --a.timerScale
    local countPx = math.max(7, math.floor(size * 0.4 )) --* a.countScale + 0.5))
    local auraOffsetFromPortrait = 16
    for name, set in pairs(b.auraSets) do
        local bar = (name == "debuffs") and b.health or b.power
        set.onLeft = ((name == "debuffs") == healthOnLeft)
        set.size, set.gap = size, a.spacing
        set.timerPx, set.countPx = timerPx, countPx
        set.max = math.max(1, a.maxCount)
        set.container:ClearAllPoints()

        if set.onLeft then
            set.container:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", (PX - auraOffsetFromPortrait), PY + 3)
        else
            set.container:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", -(PX - auraOffsetFromPortrait), PY + 3)
        end
    end
end

function ns.UpdateAuras(b)
    -- updated to always use the alt method.
    local cfg = ns.Cfg(b.unit).auras
    if not cfg.enabled then
        if b.altAuras then
            for _, native in pairs(b.altAuras) do
                if native and native.Hide then pcall(native.Hide, native) end
            end
        end
        return
    end

    local unitID = API.Unit.Exists(b.unit) and (API.Unit.GUID(b.unit) or API.Unit.Name(b.unit) or b.unit) or nil

    if not b.altAuras then
        b.altAuras = {}
    end
    b.altAuras._unitID = unitID

    for _, name in ipairs({ "debuffs", "buffs" }) do
        local set = b.auraSets[name]
        local native = b.altAuras[name]

        if not native then
            local ok, frame = API.Aura.CreateContainer(b.root)
            if not ok or not frame then
                ns.Print("Alternative aura method failed to create " .. name .. " AuraContainer for " .. b.unit .. ": " .. tostring(frame or "unknown"))
                return
            end

            native = frame
            b.altAuras[name] = native
            native._crUnit = b.unit
            native._crNativeSize = math.max(8, math.floor((set.size or 16) + 0.5))
            native._crNativeGap = cfg.spacing
            native:SetFrameLevel(b.root:GetFrameLevel() + 2)
            native:Hide()
        end
        native:ClearAllPoints()
        if set.onLeft then
            native:SetPoint("BOTTOMRIGHT", set.container, "BOTTOMRIGHT", 0, 0)
        else
            native:SetPoint("BOTTOMLEFT", set.container, "BOTTOMLEFT", 0, 0)
        end

        if native and native.AddAuraGroup and not native._crReady then
            local ok, err = pcall(function()
                native:AddAuraGroup(name, set.filter, {
                    maxFrameCount = cfg.maxCount,
                    layout = {
                        elementWidth = native._crNativeSize or 16,
                        elementHeight = native._crNativeSize or 16,
                        elementSpacing = native._crNativeGap or cfg.spacing,
                        lineSpacing = native._crNativeGap or cfg.spacing,
                        groupSpacing = 0,
                        groupLineSpacing = 0,
                        forceNewLine = false,
                    },
                    initializeFrame = function(button)
                        button._crNativeSize = native._crNativeSize or 16
                        API.Aura.InitButton(button, name == "debuffs", set, b)
                    end,
                })
                native:UpdateAllAuras()
            end)
            if not ok then
                native:Hide()
                native._crReady = false
                ns.Print("Native aura method failed for " .. b.unit .. " " .. name .. ": " .. tostring(err))
                return
            end
            native._crReady = true
        end

        if native and native._crReady then
            local ok, err = pcall(function()
                native:ClearAllPoints()
                if set.onLeft then
                    native:SetPoint("BOTTOMRIGHT", set.container, "BOTTOMRIGHT", 0, 0)
                else
                    native:SetPoint("BOTTOMLEFT", set.container, "BOTTOMLEFT", 0, 0)
                end

                if native.SetFlowLayoutGrowthDirection then
                    -- when onLeft, the direction is 0, not -1 to prevent the appearance of icons shifting more and more to the left.
                    local dirX = set.onLeft and 0 or 1
                    pcall(native.SetFlowLayoutGrowthDirection, native, dirX, 1)
                end

                if native.SetUnit then
                    pcall(native.SetUnit, native, nil)
                end
                if native.ClearAllAuras then
                    pcall(native.ClearAllAuras, native)
                end
                native:Hide()
                native._crUnit = b.unit

                if native.SetEnabled then native:SetEnabled(true) end
                if native.SetUnit then native:SetUnit(b.unit) end
                if native.UpdateAllAuras then native:UpdateAllAuras() end
                if API.Unit.Exists(b.unit) then
                    native:Show()
                else
                    native:Hide()
                end
            end)
            if not ok then
                native:Hide()
                native._crReady = false
                ns.Print("Native aura method update failed for " .. b.unit .. " " .. name .. ": " .. tostring(err))
                return
            end

        end
    end
end
