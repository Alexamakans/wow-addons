-- Settings. Shared helpers, events and settings loading are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    enabled = true,
    cursor = "AttackCursor", -- an Enum.Cursormode key, from ns.CURSORS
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
