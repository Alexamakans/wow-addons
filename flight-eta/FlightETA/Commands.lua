-- /flighteta (also /feta): open or close the route planner.
local _, ns = ...

SLASH_FLIGHTETA1 = "/flighteta"
SLASH_FLIGHTETA2 = "/feta"
SlashCmdList.FLIGHTETA = function()
    ns.Planner:Toggle()
end
