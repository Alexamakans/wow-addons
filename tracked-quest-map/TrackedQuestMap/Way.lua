-- /way: the game's own map pin, with its arrow, at typed coordinates.
--   /way 45.2 63.8              on the open world map, or the zone you're in
--   /way Westfall 45.2 63.8     on a named zone (or "#<map ID>")
--   /way clear                  removes the pin
local _, ns = ...
local Way = {}
ns.Way = Way

-- "Westfall 45.2, 63.8 some note" -> "Westfall", 45.2, 63.8. The zone is "" when none
-- is given; anything after the coordinates is ignored. nil if there are none.
function Way.Parse(msg)
    msg = msg:gsub("[()]", " ")
    local id, rest = msg:match("^%s*(#%d+)%s+(.*)$")
    if id then msg = rest end
    -- Decimal commas: "45,2 63,8".
    msg = msg:gsub("(%d+),(%d+)%s+(%d+),(%d+)", "%1.%2 %3.%4")
    local zone, x, y = msg:match("^%s*(.-)%s*(%d+%.?%d*)%s*[,%s]%s*(%d+%.?%d*)")
    x, y = tonumber(x), tonumber(y)
    if not x or not y or x > 100 or y > 100 then return nil end
    return id or zone, x, y
end

-- The map ID of the zone whose name fits best, or nil.
function Way.FindZone(name)
    local id = tonumber(name:match("^#(%d+)$"))
    if id then return C_Map.GetMapInfo(id) and id or nil end
    local root = C_Map.GetFallbackWorldMapID()
    local info = C_Map.GetMapInfo(root)
    while info and info.parentMapID and info.parentMapID ~= 0 do
        root = info.parentMapID
        info = C_Map.GetMapInfo(root)
    end
    local query = name:gsub("'", "")
    local best, bestScore, bestName
    for _, zone in ipairs(C_Map.GetMapChildrenInfo(root, Enum.UIMapType.Zone, true) or {}) do
        local zoneName = zone.name:gsub("'", "")
        local score = ns.FuzzyScore(query, zoneName)
        -- Below 2 only the letters' order matches: too loose to send someone there.
        if score and score >= 2 and (not best or score > bestScore
            or (score == bestScore and #zoneName < #bestName)) then
            best, bestScore, bestName = zone.mapID, score, zoneName
        end
    end
    return best
end

-- Pins x, y (0 to 100) on a map and points the arrow at it. Maps that refuse pins (some
-- cities, say) hand it up to the parent map, at the same place in the world. Returns
-- whether it was set.
function Way.Set(mapID, x, y)
    x, y = x / 100, y / 100
    local continent, world
    while not C_Map.CanSetUserWaypointOnMap(mapID) do
        if not world then
            continent, world = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(x, y))
        end
        local info = C_Map.GetMapInfo(mapID)
        local parent = info and info.parentMapID
        if not world or not parent or parent == 0 then return false end
        local _, pos = C_Map.GetMapPosFromWorldPos(continent, world, parent)
        if not pos then return false end
        mapID, x, y = parent, pos:GetXY()
    end
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x, y))
    C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    return true
end

SLASH_TRACKEDQUESTMAPWAY1 = "/way"
SlashCmdList.TRACKEDQUESTMAPWAY = function(msg)
    if msg:lower():match("^%s*clear%s*$") then
        C_Map.ClearUserWaypoint()
        return
    end
    local zone, x, y = Way.Parse(msg)
    if not zone then
        ns.Print("/way 45.2 63.8, /way Westfall 45.2 63.8 or /way clear")
        return
    end
    local mapID
    if zone ~= "" then
        mapID = Way.FindZone(zone)
        if not mapID then ns.Print(("no zone called \"%s\"."):format(zone)) return end
    elseif WorldMapFrame and WorldMapFrame:IsShown() then
        mapID = WorldMapFrame:GetMapID()
    else
        mapID = C_Map.GetBestMapForUnit("player")
    end
    if not (mapID and Way.Set(mapID, x, y)) then ns.Print("the game doesn't allow a pin there.") end
end
