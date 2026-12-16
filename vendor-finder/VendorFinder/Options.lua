-- Options window: Esc > Options > AddOns > VendorFinder.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    ns.MinimapButton.Checkbox(o)
    o:Checkbox("waypointOnFind", "Set a waypoint on /find",
        "/find <item> puts the map waypoint on the nearest vendor of the best match right away.")
    o:End()
end)
