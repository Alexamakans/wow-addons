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

local function byScoreThenName(a, b)
    if a.score ~= b.score then return a.score > b.score end
    return a.name:lower() < b.name:lower()
end

-- With an empty query every item is listed, by name.
-- here = { continent, wx, wy } is the player's world position, or nil when unknown.
-- Returns { { itemID, name, score, vendors = { { npcID, name, mapID, x, y, continent,
-- wx, wy, distance, price }, ... } }, ... }, best match first.
function Find.Items(store, faction, query, here)
    query = query or ""
    local all = not query:match("%S") and 0 -- nothing typed: every named item, by name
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
    table.sort(rows, byScoreThenName)
    return rows
end

-- "/find @Name item": the player's name and the item text, or nil when the text doesn't
-- start with @Name.
function Find.ParseFor(text)
    local name, rest = (text or ""):match("^@([^%s@]+)%s*(.-)%s*$")
    return name, rest
end

-- The vendor of an item row to send the player to: the nearest one with a known
-- position, or nil if none has one.
function Find.Nearest(row)
    local v = row and row.vendors[1]
    if v and v.mapID then return v end
end
