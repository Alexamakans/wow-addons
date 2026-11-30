-- Settings. Shared helpers, events and settings loading are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    enabled = true,
    cursor = "AttackCursor", -- a ns.CURSORS key: an Enum.Cursormode key, an image's name, or "custom"
    customPath = "Interface\\AddOns\\EnemyCursor\\Custom", -- the "custom" cursor's image
    -- Where in the frame the cursor is set (see Hooks.lua). All on; switchable to
    -- compare how much each one helps against the game's own cursor.
    hookOnUpdate = true,
    hookTicker = true,
    hookCursorChanged = true,
    hookMouseover = true,
    hookAnimation = true,
    hookTooltip = true,
    anyUnit = false, -- testing: swap over every unit (NPCs, friendlies), not just enemy players
}
