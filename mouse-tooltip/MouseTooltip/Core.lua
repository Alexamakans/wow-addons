-- Settings and the tooltip hook. Shared helpers, events and settings loading
-- are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    enabled = true, -- move default-anchored tooltips to the cursor
    offsetX = 20,   -- pixels right of the cursor
    offsetY = 0,    -- pixels up from the cursor
    defaultInCombat = false, -- in combat, leave tooltips in the game's default position
}

-- GameTooltip_SetDefaultAnchor is what the UI calls for tooltips that have no
-- position of their own (world units, unit frames, many buttons). It anchors to
-- the bottom-right corner; we re-anchor to the cursor right after it.
-- ANCHOR_CURSOR_RIGHT follows the mouse and accepts an offset.
function ns.OnDefaultAnchor(tooltip, parent)
    local s = ns.settings
    if not (s and s.enabled) then return end
    if s.defaultInCombat and UnitAffectingCombat("player") then return end
    tooltip:SetOwner(parent, "ANCHOR_CURSOR_RIGHT", s.offsetX, s.offsetY)
end

hooksecurefunc("GameTooltip_SetDefaultAnchor", function(...) ns.OnDefaultAnchor(...) end)
