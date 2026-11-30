-- Options window: Esc > Options > AddOns > EnemyCursor (or /enemycursor options).
local _, ns = ...

local function refresh() ns.Swap.Refresh() end

local HOOKS = {
    { "hookOnUpdate", "Frame update", "Every frame, from the UI's frame update." },
    { "hookTicker", "Timer", "Every frame, from a timer, which runs at another point in the frame." },
    { "hookCursorChanged", "Cursor change", "Whenever the game changes the cursor." },
    { "hookMouseover", "Hover change", "When the unit under the mouse changes." },
    { "hookAnimation", "Animation update", "Every frame, from an animation, which updates separately." },
    { "hookTooltip", "Tooltip update", "When the hover tooltip updates." },
}

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("enabled", "Change the cursor over enemy players",
        "While the mouse is over a player of the other faction, the cursor becomes the one you chose.", refresh)
    o:Button("Cursor", "Choose...", ns.Picker.Show, "Opens the cursor picker.")
    o:Checkbox("noFlicker", "No flicker (game-drawn cursor)",
        "Turns the game's hardware cursor off (HardwareCursor 0), so the game draws the cursor itself and yours stops flickering. "
        .. "The cursor may lag the mouse slightly at low frame rates. Unticking turns the hardware cursor back on.",
        ns.Swap.ApplyCursorDrawing)
    o:Dropdown("cantRange", "\"Can't\" version beyond", {
        { 3, "About 10 yards" }, { 4, "About 28 yards" }, { 0, "Never" },
    }, "Out of range the cursor shows its \"can't\" version, as the game's own cursors do. Not in combat; not for your own image.", refresh)
    o:Header("When to set the cursor")
    for _, h in ipairs(HOOKS) do o:Checkbox(h[1], h[2], h[3] ..
        " The game puts its own cursor back every frame; more of these on means less flicker.", refresh) end
    o:Header("Testing")
    o:Checkbox("anyUnit", "Every unit, not just enemy players",
        "For testing: the cursor changes over every NPC, monster and friendly player too.", refresh)
    o:End()
end)
