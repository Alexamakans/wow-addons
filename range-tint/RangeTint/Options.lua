-- Options window: Esc > Options > AddOns > RangeTint (or /rangetint options).
local _, ns = ...

local function refresh()
    ns.Range.Clear()
    ns.Range.Refresh()
end

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("enabled", "Tint out-of-range buttons",
        "Action button icons turn this colour while your target is out of the action's range.", refresh)
    o:ColorSwatch("color", "Colour", "The colour of an out-of-range icon.", refresh)
    o:End()
end)
