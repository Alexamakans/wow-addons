-- The flight masters on each continent, from the game, and the signature of the set the
-- character has discovered (Routes). Works anywhere, not just at a flight master.
-- Which ones are discovered comes from the flight map (Routes.Known): away from it, the
-- game calls every flight master discovered on Forever.
local _, ns = ...
local FlightMasters = {}
ns.FlightMasters = FlightMasters

FlightMasters.CONTINENTS = {
    { mapID = 1414, name = "Kalimdor" },
    { mapID = 1415, name = "Eastern Kingdoms" },
}

-- Continent map -> the continent ID in Nodes.lua (UnitPosition's instance).
FlightMasters.CONTINENT_OF = { [1414] = 1, [1415] = 0 }

local names = {} -- nodeID -> name, from the last List

-- Whether the player's faction can use a node, as the world map decides.
local function usable(node)
    local faction = UnitFactionGroup("player")
    if node.faction == Enum.FlightPathFaction.Horde then return faction == "Horde" end
    if node.faction == Enum.FlightPathFaction.Alliance then return faction == "Alliance" end
    return true
end

-- The flight masters on a continent map the player's faction can use:
-- { nodeID, name, x, y (0–1 on the map), discovered }. Undiscovered ones only if asked,
-- and never stops that can't be discovered (Nodes.lua: the druids' Nighthaven stops,
-- the Eastern Plaguelands towers), which the game lists as flight masters too.
function FlightMasters.List(mapID, includeUndiscovered)
    local known = ns.Routes.Known(ns.data, UnitGUID("player"))
    local list = {}
    for _, node in ipairs(C_TaxiMap.GetTaxiNodesForMap(mapID) or {}) do
        if usable(node) then
            names[node.nodeID] = node.name
            local discovered = known[node.nodeID] == true
            local stop = ns.Nodes[node.nodeID]
            if discovered or (includeUndiscovered and not (stop and stop.undiscoverable)) then
                local x, y = node.position:GetXY()
                list[#list + 1] = { nodeID = node.nodeID, name = node.name, x = x, y = y,
                    discovered = discovered }
            end
        end
    end
    return list
end

-- The signature of the character's discovered flight masters, on every continent.
function FlightMasters.Signature()
    return ns.Routes.Signature(ns.Routes.KnownList(ns.data, UnitGUID("player")))
end

-- Whether the character has opened a flight map on a continent map since FlightETA
-- started keeping track (so its flight masters are known).
function FlightMasters.HasKnown(mapID)
    local continent = FlightMasters.CONTINENT_OF[mapID]
    local byContinent = ns.data.known[UnitGUID("player")]
    return byContinent ~= nil and byContinent[continent] ~= nil
end

-- The continent map the player is on (one of CONTINENTS), or nil.
function FlightMasters.PlayerContinent()
    local mapID = C_Map.GetBestMapForUnit("player")
    while mapID and mapID ~= 0 do
        for _, c in ipairs(FlightMasters.CONTINENTS) do
            if c.mapID == mapID then return mapID end
        end
        local info = C_Map.GetMapInfo(mapID)
        mapID = info and info.parentMapID
    end
    return nil
end

function ns.NodeName(nodeID)
    return names[nodeID] or ("#" .. nodeID)
end
