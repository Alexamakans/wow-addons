-- Settings and the saved vendor store. Shared helpers, events and settings loading are
-- in Common.lua.
local _, ns = ...
ns.COLOR = "ffd27f"

ns.DEFAULTS = {
    showMinimap = true, -- the minimap button
    minimapAngle = 210, -- where it sits on the minimap's edge (degrees)
    waypointOnFind = true,
    windowPoint = "CENTER",
    windowX = 0,
    windowY = 0,
}

-- Vendors are kept per faction: "Alliance", "Horde", or "Neutral" before a Pandaren picks.
function ns.Faction()
    return UnitFactionGroup("player") or "Neutral"
end

ns.OnLoaded(function()
    VendorFinderData = VendorFinderData or {}
    ns.store = ns.Store.New(VendorFinderData)
end)
