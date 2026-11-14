-- Options window: Esc > Options > AddOns > MouseTooltip (or /mtt options).
local _, ns = ...

local function pixels(v) return ("%d px"):format(v) end

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("enabled", "Show tooltips at the cursor",
        "Move tooltips that normally appear in the bottom-right corner to the mouse cursor.")
    o:Checkbox("defaultInCombat", "Default position in combat",
        "While you are in combat, tooltips stay in the game's default position instead of following the cursor. A tooltip already showing when combat starts or ends moves the next time it opens.")
    o:Slider("offsetX", "Horizontal offset", "Distance from the cursor. Positive is right.", -200, 200, 1, pixels)
    o:Slider("offsetY", "Vertical offset", "Distance from the cursor. Positive is up.", -200, 200, 1, pixels)
    o:End()
end)
