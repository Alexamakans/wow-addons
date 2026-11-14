-- An ETA line in the flight map's tooltip for each destination: "ETA 2:35", "ETA ~2:35"
-- (from converted or reverse timings) or "ETA not timed yet". Both the modern flight
-- map (Blizzard_FlightMap, loaded on demand) and the older TaxiFrame are covered.
local _, ns = ...

function ns.TripText(slot)
    local nodes = ns.Flight.RouteTo(slot)
    if not nodes then return nil end
    local t, estimated = ns.Timings.Trip(ns.data, nodes, ns.HasFrequentFlier())
    if not t then return "ETA not timed yet" end
    return "ETA " .. (estimated and "~" or "") .. ns.Timings.FormatTime(t)
end

local function addLine(slot)
    if not (slot and ns.data and ns.settings and ns.settings.mapTooltips) then return end
    local text = ns.TripText(slot)
    if not text then return end
    GameTooltip:AddLine(text, 1, 1, 1)
    GameTooltip:Show()
end

-- Pins copy the mixin's methods when created, so the hook must be in place before the
-- map first opens: right when Blizzard_FlightMap loads.
local hooked = false
local function hookFlightMap()
    if hooked or not FlightMap_FlightPointPinMixin then return end
    hooked = true
    hooksecurefunc(FlightMap_FlightPointPinMixin, "OnMouseEnter", function(pin)
        addLine(pin.taxiNodeData and pin.taxiNodeData.slotIndex)
    end)
end

hookFlightMap()
ns.On("ADDON_LOADED", function(name)
    if name == "Blizzard_FlightMap" then hookFlightMap() end
end)

if TaxiNodeOnButtonEnter then
    hooksecurefunc("TaxiNodeOnButtonEnter", function(button) addLine(button:GetID()) end)
end
