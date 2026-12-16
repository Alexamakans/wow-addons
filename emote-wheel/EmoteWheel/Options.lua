-- Options window: Esc > Options > AddOns > EmoteWheel.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    ns.MinimapButton.Checkbox(o)
    o:Button("Emotes", "Choose", function() ns.Editor:Toggle() end,
        "Pick each wheel's slices (also /emotewheel).")
    o:Slider("scale", "Wheel size", "How big the wheel is.", 0.6, 1.6, 0.05,
        function(v) return ("%d%%"):format(v * 100 + 0.5) end)
    o:Checkbox("tapKeepsOpen", "Quick tap keeps it open",
        "Tap the key instead of holding it and the wheel stays open: click an emote, or right-click or Esc to close.")
    o:End()
end)
