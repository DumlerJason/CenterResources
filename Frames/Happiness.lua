local ADDON, ns = ...

-- Pet happiness badge on the portrait edge (mood-coloured disc + Blizzard's happiness face).
-- The data comes from API/Pet.lua; if the face texture is missing, only the coloured disc shows.
local API = ns.API
local ShowBadge = ns.Widgets.ShowBadge

local HAPPY_COORDS = {
    [1] = { 0.375,  0.5625, 0, 0.359375 },  -- unhappy
    [2] = { 0.1875, 0.375,  0, 0.359375 },  -- content
    [3] = { 0,      0.1875, 0, 0.359375 },  -- happy
}
local MOOD = {
    [1] = { "Unhappy", 0.9, 0.2, 0.2 },
    [2] = { "Content", 1.0, 0.85, 0.2 },
    [3] = { "Happy",   0.2, 0.9, 0.2 },
}

function ns.ShowHappinessTooltip(b)
    local h, dmg, loy = API.Pet.Read()
    if not h then return end
    local m = MOOD[h]
    ns.AnchorTooltip(b)
    GameTooltip:ClearLines()
    GameTooltip:SetText("Pet is " .. m[1], m[2], m[3], m[4])
    if dmg then
        GameTooltip:AddLine(string.format("Damage: %d%%", dmg), 1, 1, 1)
    end
    if loy and loy ~= 0 then
        GameTooltip:AddLine(loy > 0 and "Gaining loyalty" or "Losing loyalty", 0.8, 0.8, 0.8)
    end
    GameTooltip:Show()
end

function ns.UpdateHappiness(b)
    if b.unit ~= "pet" or not b.happyPip then return end
    local h = (ns.Cfg("pet").happiness ~= "off") and API.Pet.Read() or nil
    if h then
        local c = HAPPY_COORDS[h]
        ShowBadge(b.happyPip, true)
        if API.Pet.IconUsable() then
            b.happyFace:SetTexCoord(c[1], c[2], c[3], c[4])
            b.happyFace:Show()
        else
            b.happyFace:Hide()
        end
        b.happyHit:Show()
    else
        ShowBadge(b.happyPip, false)
        b.happyFace:Hide()
        b.happyHit:Hide()
    end
end
