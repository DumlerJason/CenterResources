local ADDON, ns = ...

-- /cr textures        toggles a preview window that draws every file of the 2.21.0 artwork (folder Textures2) on a grey
--                     background. A file that is missing or misnamed shows as a green / empty square.
-- /cr textures list   prints the FileDataID the client reports for each file (see API.FileID: nil is NOT proof that an
--                     addon file is missing, the preview is the real test).
-- Widgets only; nothing here runs unless the command is used.
local API = ns.API
local S = ns.Style
local W = ns.Widgets

local NAME = "CenterResourcesTexturePreview"
local frame

-- (group title, files, tile width, tile height, tiles per row, x gap)
local GROUPS = {
    { title = "Portrait (128x128, shown at 96x96)", files = S.FILES.portrait, w = 96,  h = 96, perRow = 5 },
    { title = "Level pip (32x16, shown at 64x32)",  files = S.FILES.levelPip, w = 64,  h = 32, perRow = 5 },
    { title = "Bars (256x32, native size)",         files = S.FILES.bar,      w = 256, h = 32, perRow = 2 },
}
local PAD, GAP, LABEL_H = 14, 12, 14

local function Build()
    frame = CreateFrame("Frame", NAME, UIParent)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.08, 0.08, 1)

    local title = W.MakeText(frame, 12)
    title:SetPoint("TOPLEFT", PAD, -8)
    title:SetText("CenterResources textures (Textures2) - drag to move, /cr textures to close")

    local y, maxW = -34, 0
    for _, g in ipairs(GROUPS) do
        local head = W.MakeText(frame, 10)
        head:SetPoint("TOPLEFT", PAD, y)
        head:SetTextColor(1, 0.82, 0)
        head:SetText(g.title)
        y = y - 16
        local rowX, inRow = PAD, 0
        for _, file in ipairs(g.files) do
            if inRow == g.perRow then
                inRow, rowX = 0, PAD
                y = y - (g.h + LABEL_H + GAP)
            end
            local tile = frame:CreateTexture(nil, "ARTWORK", nil, 0)     -- grey swatch so white artwork is visible
            tile:SetPoint("TOPLEFT", frame, "TOPLEFT", rowX, y)
            tile:SetSize(g.w, g.h)
            tile:SetColorTexture(0.3, 0.3, 0.3, 1)
            local t = frame:CreateTexture(nil, "ARTWORK", nil, 1)
            t:SetPoint("TOPLEFT", tile, "TOPLEFT", 0, 0)
            t:SetSize(g.w, g.h)
            t:SetTexture(ns.TEX .. file)
            local lab = W.MakeText(frame, 9)
            lab:SetPoint("TOPLEFT", tile, "BOTTOMLEFT", 0, -1)
            lab:SetText(file)
            rowX = rowX + g.w + GAP
            inRow = inRow + 1
            if rowX > maxW then maxW = rowX end
        end
        y = y - (g.h + LABEL_H + GAP)
    end
    frame:SetSize(maxW + PAD - GAP, -y + 4)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, NAME) end     -- Escape closes it
end

function ns.ToggleTexturePreview()
    if not frame then Build() end
    frame:SetShown(not frame:IsShown())
    return frame:IsShown()
end

function ns.DescribeTextures()
    local lines = { "texture folder: " .. ns.TEX }
    -- calibration: a file the client certainly has. If this has no id either, the ids below mean nothing.
    local ref = API.FileID("Interface\\Buttons\\WHITE8X8")
    lines[#lines + 1] = "  calibration (Blizzard's WHITE8X8): " .. (ref and ("id " .. ref) or "no id - this client cannot report ids, use the preview")
    local missing = 0
    for _, group in ipairs({ "portrait", "levelPip", "bar" }) do
        for _, file in ipairs(S.FILES[group]) do
            local id = API.FileID(ns.TEX .. file .. ".tga") or API.FileID(ns.TEX .. file)
            if not id then missing = missing + 1 end
            lines[#lines + 1] = "  " .. file .. ": " .. (id and ("id " .. id) or "no id")
        end
    end
    lines[#lines + 1] = missing == 0 and "all files report an id."
        or (missing .. " file(s) report no id: only a problem if the preview (/cr textures) also shows them missing.")
    return lines
end

-- /cr bars : every frame bar's fill and the Bar.tga art drawn on it. "art" is the extra texture that carries Bar.tga (cropped to
-- its middle-centre slice and anchored to the fill region); "art size" is the size of the filled part it covers.
function ns.DescribeBars()
    local B = S.BAR
    local function F(v) return type(v) == "number" and string.format("%.3f", v) or "?" end
    local c = B.crop
    local lines = { "bar artwork: fill = middle-centre slice, border pad " .. B.padX .. " x " .. B.padY .. " px | art crop u "
        .. F(c[1]) .. ".." .. F(c[2]) .. ", v " .. F(c[3]) .. ".." .. F(c[4]) .. " | style " .. tostring(ns.DB.general.barStyle) }
    for _, unit in ipairs(ns.UNITS) do
        local b = ns.blocks[unit]
        if b then
            for _, name in ipairs({ "health", "power" }) do
                local bar = b[name]
                local art = bar.fillArt
                local w, h = bar:GetSize()
                local aw, ah
                if art and art.GetSize then aw, ah = art:GetSize() end
                local tc = ""
                if art and art.GetTexCoord then
                    local ok, ulx, uly, _, _, _, _, lrx, lry = pcall(art.GetTexCoord, art)
                    if ok then tc = " | art texcoord " .. F(ulx) .. "," .. F(uly) .. " .. " .. F(lrx) .. "," .. F(lry) end
                end
                lines[#lines + 1] = "  " .. unit .. " " .. name .. ": fill " .. F(w) .. "x" .. F(h) .. " | border " .. tostring(bar.border)
                    .. " | art " .. (art and (art:IsShown() and "shown" or "hidden") or "none") .. " size " .. F(aw) .. "x" .. F(ah) .. tc
                    .. " | value " .. F(bar:GetValue()) .. "/" .. F(select(2, bar:GetMinMaxValues()))
            end
            lines[#lines + 1] = "  " .. unit .. " reach beyond the portrait: " .. F(ns.BarReach(ns.Cfg(unit))) .. " px"
        end
    end
    return lines
end
