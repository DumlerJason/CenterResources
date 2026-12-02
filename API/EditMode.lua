local ADDON, ns = ...

-- Edit Mode: which layout is active?
local E = {}
ns.API.EditMode = E

-- Returns the active layout's name, or nil when the client will not say.
function E.LayoutName()
    -- Preferred: Blizzard's own manager knows the active layout (presets included).
    if EditModeManagerFrame and EditModeManagerFrame.GetActiveLayoutInfo then
        local ok, info = pcall(EditModeManagerFrame.GetActiveLayoutInfo, EditModeManagerFrame)
        if ok and type(info) == "table" and type(info.layoutName) == "string" then
            return info.layoutName
        end
    end
    -- Fallback: raw API. Preset layouts (Modern, Classic) come first in the index
    -- space but are not in the returned list.
    if C_EditMode and C_EditMode.GetLayouts then
        local ok, info = pcall(C_EditMode.GetLayouts)
        if ok and type(info) == "table" and info.activeLayout then
            local idx = info.activeLayout
            if idx == 1 then return "Modern" end
            if idx == 2 then return "Classic" end
            local entry = info.layouts and info.layouts[idx - 2]
            if entry and entry.layoutName then return entry.layoutName end
            return "Layout" .. idx
        end
    end
    return nil
end
