-- Options window: Esc > Options > AddOns > FlightETA.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("showBar", "Show a countdown bar in flight",
        "Shows the destination and time left while flying. Drag to move.")
    o:Checkbox("mapTooltips", "Show ETAs on the flight map",
        "Adds the flight time to each destination's tooltip.")
    o:Checkbox("showOnWorldMap", "Show flight masters on the world map",
        "Pins on continent and zone maps. Hover one for its name.",
        function() ns.WorldMap.Refresh() end)
    o:Checkbox("showUndiscovered", "Show undiscovered flight masters",
        "Greyed out on the /flighteta map and the world map. Their routes aren't known.",
        function() ns.Planner:Refresh(); ns.WorldMap.Refresh() end)
    o:Button("Bar position", "Reset", function() ns.Bar:ResetPosition() end,
        "Move the countdown bar back to the top of the screen.")
    o:End()
end)
