-- The player's position on the map and in the world, and the map waypoint.
local _, ns = ...

local Position = {}
ns.Position = Position

-- { mapID, x, y, continent, wx, wy } for where a unit stands, or nil where the game
-- gives no position: inside most instances, and for anyone outside your party or raid.
function Position.Unit(unit)
    local mapID = C_Map.GetBestMapForUnit(unit)
    if type(mapID) ~= "number" then return nil end
    local pos = C_Map.GetPlayerMapPosition(mapID, unit)
    if not pos then return nil end
    local continent, world = C_Map.GetWorldPosFromMapPos(mapID, pos)
    if type(continent) ~= "number" or not world then return nil end
    local x, y = pos:GetXY()
    return { mapID = mapID, x = x, y = y, continent = continent, wx = world.x, wy = world.y }
end

function Position.Player()
    return Position.Unit("player")
end

-- The party or raid unit token of the group member called name ("Name" or
-- "Name-Realm"), or nil if nobody in the group has that name.
function Position.GroupUnit(name)
    if not name then return nil end
    local short = name:match("^[^-]+"):lower()
    local raid = IsInRaid()
    for i = 1, GetNumGroupMembers() do
        local unit = raid and ("raid" .. i) or ("party" .. i)
        local n = UnitName(unit)
        if type(n) == "string" and not ns.IsSecret(n) and n:lower() == short then return unit end
    end
end

-- The zone (map) name for a map ID.
function Position.MapName(mapID)
    local info = mapID and C_Map.GetMapInfo(mapID)
    return info and info.name
end

-- Puts the map waypoint on a vendor (a Find vendor entry) and tracks it, so the arrow
-- and the map pin point at it. Maps that refuse waypoints (some cities, say) hand it up
-- to the parent map. Returns whether it was set.
function Position.SetWaypoint(v)
    if not (v and v.mapID and v.x and v.y) then return false end
    local mapID, x, y = v.mapID, v.x, v.y
    while not C_Map.CanSetUserWaypointOnMap(mapID) do
        local info = C_Map.GetMapInfo(mapID)
        local parent = info and info.parentMapID
        if not parent or parent == 0 or not v.wx then return false end
        local _, pos = C_Map.GetMapPosFromWorldPos(v.continent, CreateVector2D(v.wx, v.wy), parent)
        if not pos then return false end
        mapID, x, y = parent, pos:GetXY()
    end
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x, y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    end
    return true
end
