local ADDON, ns = ...

-- Optionally hide Blizzard's own unit frames. We only touch alpha and the clickable
-- area (no re-parenting, no moving), which is the least likely way to cause taint.
local BLIZZ = {
                player = "PlayerFrame",
                target = "TargetFrame",
                targettarget = "TargetFrameToT",
                pet = "PetFrame",
                focus = "FocusFrame"
            }
local hooked, hidden, touched = {}, {}, {}
local settingAlpha = false

local function SetFrameHidden(f, hide)
    if hide then
        if not hooked[f] then
            hooked[f] = true
            hooksecurefunc(f, "SetAlpha", function(self, a)
                if hidden[self] and a ~= 0 and not settingAlpha then
                    settingAlpha = true
                    self:SetAlpha(0)
                    settingAlpha = false
                end
            end)
        end
        hidden[f] = true
        touched[f] = true
        settingAlpha = true
        f:SetAlpha(0)
        settingAlpha = false
        f:SetHitRectInsets(10000, 10000, 10000, 10000)
    elseif touched[f] then
        hidden[f] = nil
        touched[f] = nil
        f:SetAlpha(1)
        f:SetHitRectInsets(0, 0, 0, 0)
    end
end

function ns.ApplyBlizzard(unit)
    local f = _G[BLIZZ[unit]]
    if f then SetFrameHidden(f, ns.Cfg(unit).hideDefault) end
end

-- Blizzard's own buff / debuff / weapon-enchant bars (global option on the General tab).
-- Same method as the unit frames: alpha 0 + a huge hit-rect inset. Frames that do not exist
-- on this client are skipped.
local AURA_BAR_FRAMES = { "BuffFrame", "DebuffFrame", "TemporaryEnchantFrame" }
function ns.ApplyAuraBars()
    local hide = ns.DB.general.hideAuraBars and true or false
    for _, name in ipairs(AURA_BAR_FRAMES) do
        local f = _G[name]
        if f then SetFrameHidden(f, hide) end
    end
end
