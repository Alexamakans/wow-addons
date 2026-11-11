-- Find: the items a faction's vendors sell that match a search, each with its vendors,
-- nearest first. Ranked by ns.FuzzyScore (Common.lua), like GlobalInventory's search.
-- Pure Lua: touches no WoW globals.
local _, ns = ...

local Find = {}
ns.Find = Find

-- Straight-line distance in yards, or nil when either position is unknown or the two
-- are on different continents.
local function distance(here, v)
    if not (here and v.wx and here.continent == v.continent) then return nil end
    local dx, dy = v.wx - here.wx, v.wy - here.wy
    return math.sqrt(dx * dx + dy * dy)
end

-- Known distance first (nearest first), then vendors with a position elsewhere, then
-- vendors with no position; by name within each.
local function byDistance(a, b)
    if (a.distance ~= nil) ~= (b.distance ~= nil) then return a.distance ~= nil end
    if a.distance and a.distance ~= b.distance then return a.distance < b.distance end
    if (a.mapID ~= nil) ~= (b.mapID ~= nil) then return a.mapID ~= nil end
    return (a.name or "") < (b.name or "")
end

-- Best match first; then the item whose nearest vendor is closest (same order as
-- byDistance: known distance, then a position elsewhere, then none); then by name.
local function byScoreThenNearest(a, b)
    if a.score ~= b.score then return a.score > b.score end
    local va, vb = a.vendors[1], b.vendors[1]
    if (va.distance ~= nil) ~= (vb.distance ~= nil) then return va.distance ~= nil end
    if va.distance and va.distance ~= vb.distance then return va.distance < vb.distance end
    if (va.mapID ~= nil) ~= (vb.mapID ~= nil) then return va.mapID ~= nil end
    return a.name:lower() < b.name:lower()
end

-- With an empty query every item is listed, nearest first.
-- here = { continent, wx, wy } is the player's world position, or nil when unknown.
-- Returns { { itemID, name, score, vendors = { { npcID, name, mapID, x, y, continent,
-- wx, wy, distance, price }, ... } }, ... }, best match first.
function Find.Items(store, faction, query, here)
    query = query or ""
    local all = not query:match("%S") and 0 -- nothing typed: every named item, nearest first
    local byItem, rows = {}, {}
    for npcID, v in store:Vendors(faction) do
        for itemID, price in pairs(v.items) do
            local row = byItem[itemID]
            if row == nil then
                local name = store:ItemName(itemID)
                local score = name and (all or ns.FuzzyScore(query, name))
                row = score and { itemID = itemID, name = name, score = score, vendors = {} } or false
                byItem[itemID] = row
                if row then rows[#rows + 1] = row end
            end
            if row then
                row.vendors[#row.vendors + 1] = {
                    npcID = npcID, name = v.name, mapID = v.mapID, x = v.x, y = v.y,
                    continent = v.continent, wx = v.wx, wy = v.wy,
                    distance = distance(here, v), price = price,
                }
            end
        end
    end
    for _, row in ipairs(rows) do table.sort(row.vendors, byDistance) end
    table.sort(rows, byScoreThenNearest)
    return rows
end

-- "/find @Name item": the player's name and the item text, or nil when the text doesn't
-- start with @Name.
-- The name is the character's full name ("First Last"), the first two words after @.
function Find.ParseFor(text)
    local after = (text or ""):match("^@(.*)$")
    if not after then return nil end
    return ns.SplitLeadingName(after)
end

-- The vendor of an item row to send the player to: the nearest one with a known
-- position, or nil if none has one.
function Find.Nearest(row)
    local v = row and row.vendors[1]
    if v and v.mapID then return v end
end
