local ADDON, ns = ...

-- Colours, portrait, name / level text and the status icons around the portrait.
-- What to show is decided in Logic/ (Colors.lua, Status.lua); this file only draws it.
local API, Logic = ns.API, ns.Logic
local S = ns.Style
local ART, PVP_COLORS, PVP_ICONS, PVP_TC = S.ART, S.PVP_COLORS, S.PVP_ICONS, S.PVP_TC
local ShowBadge = ns.Widgets.ShowBadge
local W = ns.Widgets

function ns.UpdateColors(b)
    local g = ns.DB.general
    local unit = b.unit
    -- Health bar colour (see Logic.HealthColor for the rules).
    b.health:SetStatusBarColor(Logic.HealthColor(unit))
    if g.showRing then
        b.ring:SetVertexColor(Logic.RingColor(b.unit))
    end
end

function ns.UpdatePortrait(b)
    local unit = b.unit
    API.Unit.SetPortrait(b.portrait, API.Unit.Exists(unit) and unit or "player")
    -- Choose which part of the portrait image shows through the mask. The window can't leave the
    -- image, so shifting needs some zoom (portraitZoom > 1) to have anywhere to move.
    do
        local h  = 0.5 / ART.portraitZoom
        local cy = math.max(h, math.min(1 - h, 0.5 - ART.portraitShift))
        b.portrait:SetTexCoord(0.5 - h, 0.5 + h, cy - h, cy + h)
    end
    b.portrait:SetDesaturated(API.Unit.Exists(unit) and API.Unit.IsDeadOrGhost(unit) and true or false)
end

function ns.UpdateInfo(b)
    local unit = b.unit
    if not API.Unit.Exists(unit) then
        b.name:SetText(""); b.level:SetText("")
        ShowBadge(b.levelBG, false)
        if b.elite then W.SetElitePip(b.elite, nil) end
        return
    end
    ShowBadge(b.levelBG, true)
    if b.elite then W.SetElitePip(b.elite, Logic.EliteKind(unit)) end
    b.name:SetText(API.Unit.Name(unit) or "")
    local lvl = API.Unit.Level(unit)
    if lvl and lvl > 0 then b.level:SetText(lvl) else b.level:SetText("??") end

    b.name:SetTextColor(1, 1, 1)
    b.level:SetTextColor(Logic.LevelColor(unit))
end

function ns.UpdateIcons(b)
    local unit = b.unit
    local st = Logic.ReadStatus(unit, b.status)
    b.status = st
    local exists = st.exists

    -- PvP pip
    local col, iconPath
    if st.pvp then
        col, iconPath = PVP_COLORS[st.pvp] or PVP_COLORS.default, PVP_ICONS[st.pvp]
    end
    if col then
        b.pvp:SetVertexColor(col[1], col[2], col[3])   -- the only coloured badge background
        ShowBadge(b.pvp, true)
        if iconPath then
            b.pvpIcon:SetTexture(iconPath)
            b.pvpIcon:SetTexCoord(unpack(PVP_TC))
            b.pvpIcon:SetDesaturated(true)   -- light grey emblem stays visible on a same-colour disc
            b.pvpIcon:Show()
        else
            b.pvpIcon:Hide()
        end
    else
        ShowBadge(b.pvp, false)
        b.pvpIcon:Hide()
    end

    local inCombat = st.inCombat
    b.combat:SetShown(inCombat);  ShowBadge(b.combatBG, inCombat)
    b.resting:SetShown(st.resting)
    local leader = st.leader
    b.leader:SetShown(leader);  ShowBadge(b.leaderBG, leader)

    local idx = st.marker
    if idx then
        API.Unit.SetRaidMarker(b.marker, idx)
        b.marker:Show()
    else
        b.marker:Hide()
    end
end
