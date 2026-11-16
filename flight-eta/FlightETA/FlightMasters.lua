-- The flight masters on each continent, from the game, and the signature of the set the
-- character has discovered (Routes). Works anywhere, not just at a flight master.
local _, ns = ...
local FlightMasters = {}
ns.FlightMasters = FlightMasters

FlightMasters.CONTINENTS = {
    { mapID = 1414, name = "Kalimdor" },
    { mapID = 1415, name = "Eastern Kingdoms" },
}

local names = {} -- nodeID -> name, from the last List

-- Whether the player's faction can use a node, as the world map decides.
local function usable(node)
    local faction = UnitFactionGroup("player")
    if node.faction == Enum.FlightPathFaction.Horde then return faction == "Horde" end
    if node.faction == Enum.FlightPathFaction.Alliance then return faction == "Alliance" end
    return true
end

-- The flight masters on a continent map the player's faction can use:
-- { nodeID, name, x, y (0–1 on the map), discovered }. Undiscovered ones only if asked.
function FlightMasters.List(mapID, includeUndiscovered)
    local list = {}
    for _, node in ipairs(C_TaxiMap.GetTaxiNodesForMap(mapID) or {}) do
        if usable(node) then
            names[node.nodeID] = node.name
            if includeUndiscovered or not node.isUndiscovered then
                local x, y = node.position:GetXY()
                list[#list + 1] = { nodeID = node.nodeID, name = node.name, x = x, y = y,
                    discovered = not node.isUndiscovered }
            end
        end
    end
    return list
end

-- The signature of the discovered flight masters on both continents, plus extraNodeID
-- (the flight master being talked to, which the game may not list as discovered yet).
function FlightMasters.Signature(extraNodeID)
    local ids = {}
    for _, c in ipairs(FlightMasters.CONTINENTS) do
        for _, node in ipairs(FlightMasters.List(c.mapID, false)) do ids[#ids + 1] = node.nodeID end
    end
    if extraNodeID then ids[#ids + 1] = extraNodeID end
    return ns.Routes.Signature(ids)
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
