-- Options window: Esc > Options > AddOns > RangeTint (or /rangetint options).
local _, ns = ...

local function refresh() ns.Range.Refresh() end

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("enabled", "Tint out-of-range buttons",
        "An action button's icon takes the tint colour while your target is out of its range.", refresh)
    o:ColorSwatch("color", "Tint colour", "Red by default.", refresh)
    o:End()
end)
