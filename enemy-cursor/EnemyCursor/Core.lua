-- Settings. Shared helpers, events and settings loading are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    enabled = true,
    cursor = "Crosshairs", -- a ns.CURSORS key: an Enum.Cursormode key, an image's name, or "custom"
    customPath = "Interface\\AddOns\\EnemyCursor\\Custom", -- the "custom" cursor's image
    pickerPoint = "CENTER", -- where the cursor picker was dragged to
    pickerX = 0,
    pickerY = 0,
    -- Where in the frame the cursor is set (see Hooks.lua). All on; switchable to
    -- compare how much each one helps against the game's own cursor.
    hookOnUpdate = true,
    hookTicker = true,
    hookCursorChanged = true,
    hookMouseover = true,
    hookAnimation = true,
    hookTooltip = true,
    -- Beyond this CheckInteractDistance index the chosen cursor's "can't" version shows,
    -- as the game greys its own out of range: 3 about 10 yards, 4 about 28, 0 never.
    cantRange = 3,
    -- Game-drawn cursor (HardwareCursor 0): our cursor no longer flickers over the world.
    noFlicker = false,
    anyUnit = false, -- testing: swap over every unit (NPCs, friendlies), not just enemy players
}
