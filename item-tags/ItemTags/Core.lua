-- Settings. Shared helpers, events and settings loading are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    showMinimap = true, -- the minimap button
    minimapAngle = 5, -- where it sits on the minimap's edge (degrees)
    showBorders = true,
    showTooltip = true,
    disenchantTag = 0, -- tag ID for the Disenchant button; 0 = a tag named "DE", -1 = none
    -- Where the window was dragged to.
    windowPoint = "CENTER",
    windowX = 0,
    windowY = 0,
}
