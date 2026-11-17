-- Options window: Esc > Options > AddOns > FlightETA.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("showBar", "Show a countdown bar in flight",
        "Shows the destination and time left while flying. Drag to move.")
    o:Checkbox("mapTooltips", "Show ETAs on the flight map",
        "Adds the flight time to each destination's tooltip.")
    o:Checkbox("showUndiscovered", "Show undiscovered flight masters on the planner",
        "Greyed out on the /flighteta map. Their routes aren't known.",
        function() ns.Planner:Refresh() end)
    o:Button("Bar position", "Reset", function() ns.Bar:ResetPosition() end,
        "Move the countdown bar back to the top of the screen.")
    o:End()
end)
