-- Settings, the saved timings and Frequent Flier. Shared helpers, events and settings
-- loading are in Common.lua.
local _, ns = ...
ns.COLOR = "80c0ff"

ns.DEFAULTS = {
    showMinimap = true, -- the minimap button
    minimapAngle = 325, -- where it sits on the minimap's edge (degrees)
    showBar = true,     -- countdown bar while flying
    mapTooltips = true, -- ETA line in the flight map's tooltips
    showOnWorldMap = true,    -- flight master pins on the world map
    showUndiscovered = false, -- undiscovered flight masters on the /flighteta and world maps
    plannerMapWidth = 900,    -- the /flighteta map's width; drag the window's corner
    plannerPoint = "CENTER",  -- where the /flighteta window was dragged to
    plannerX = 0,
    plannerY = 0,
    barPoint = "TOP",
    barX = 0,
    barY = -120,
}

-- Frequent Flier, a legacy talent: flight paths cost 50% less and the flight path
-- mount flies 20% faster.
local FREQUENT_FLIER = 1225490

-- Account-wide: every character on the account flies the same paths.
ns.OnLoaded(function()
    FlightETAData = ns.FlightLog.Init(ns.Routes.Init(ns.Timings.Init(FlightETAData or {})))
    ns.data = FlightETAData
end)

-- When and on which game build something was seen, saved with timings, routes, prices
-- and the flight log so data from before a patch can be told apart.
function ns.Stamp()
    local _, build = GetBuildInfo()
    return { b = build, t = time() }
end

function ns.HasFrequentFlier()
    if IsPlayerSpell and IsPlayerSpell(FREQUENT_FLIER) then return true end
    -- Reading an aura while the game hides auras is an error.
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then return false end
    local aura = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
        and C_UnitAuras.GetPlayerAuraBySpellID(FREQUENT_FLIER)
    return aura ~= nil
end
