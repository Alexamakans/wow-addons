-- /flighteta (also /feta): open or close the route planner.
local _, ns = ...

SLASH_FLIGHTETA1 = "/flighteta"
SLASH_FLIGHTETA2 = "/feta"
SlashCmdList.FLIGHTETA = function()
    ns.Planner:Toggle()
end

ns.MinimapButton.Setup({
    icon = "Interface\\TaxiFrame\\UI-Taxi-Icon-White", -- the world map's flight master pin
    plain = true,
    click = "show or hide the route planner",
    onClick = function() ns.Planner:Toggle() end,
})
