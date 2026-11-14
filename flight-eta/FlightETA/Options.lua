-- Options window: Esc > Options > AddOns > FlightETA.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("showBar", "Show a countdown bar in flight",
        "While flying, a bar shows the destination and the time left. Drag it to move it.")
    o:Checkbox("mapTooltips", "Show ETAs on the flight map",
        "Add the flight time to each destination's tooltip on the flight map.")
    o:Button("Bar position", "Reset", function() ns.Bar:ResetPosition() end,
        "Move the countdown bar back to the top of the screen.")
    o:End()
end)
