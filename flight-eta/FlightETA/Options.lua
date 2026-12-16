-- Options window: Esc > Options > AddOns > FlightETA.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    ns.MinimapButton.Checkbox(o)
    o:Checkbox("showBar", "Countdown bar in flight",
        "Shows the destination and time left while flying. Drag to move.")
    o:Checkbox("mapTooltips", "ETAs on the flight map",
        "Adds the flight time to each destination's tooltip.")
    o:Checkbox("showOnWorldMap", "Flight masters on the map",
        "Pins on continent and zone maps. Hover one for its name.",
        function() ns.WorldMap.Refresh() end)
    o:Checkbox("showUndiscovered", "Show undiscovered masters",
        "Greyed out on the /flighteta map and the world map. Their routes aren't known.",
        function() ns.Planner:Refresh(); ns.WorldMap.Refresh() end)
    o:Button("Bar position", "Reset", function() ns.Bar:ResetPosition() end,
        "Move the countdown bar back to the top of the screen.")
    o:End()
end)
