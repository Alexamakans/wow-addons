-- Store: the vendors seen per faction, what each sells, and item names. Pure Lua:
-- touches no WoW globals.
-- data = { version, factions = { [faction] = { [npcID] = vendor } }, items = { [itemID] = name } }
-- is the saved table and is mutated in place.
-- vendor = { name, mapID, x, y, continent, wx, wy, seen, items = { [itemID] = price } }:
-- x, y are the map position (0..1) on mapID; continent, wx, wy the world position in
-- yards; price is in copper, or -1 when the item costs something other than gold.
local _, ns = ...

local Store = {}
Store.__index = Store
ns.Store = Store

local POSITION = { "mapID", "x", "y", "continent", "wx", "wy" }

-- The NPC ID in a creature (or vehicle) GUID, or nil for anything else.
function Store.NpcID(guid)
    if type(guid) ~= "string" then return nil end
    local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
end

function Store.New(data)
    data.version = data.version or 1
    data.factions = data.factions or {}
    data.items = data.items or {}
    return setmetatable({ data = data }, Store)
end

function Store:SetItemName(itemID, name)
    if itemID and name and name ~= "" then self.data.items[itemID] = name end
end

function Store:ItemName(itemID)
    return self.data.items[itemID]
end

-- Records a visit. Items are added to what the vendor was already known to sell, never
-- removed: the merchant window can hide items (its class filter), and a vendor's stock
-- rarely changes. The position is updated only when this visit has one.
function Store:RecordVendor(faction, npcID, info, items, now)
    if not (faction and npcID) then return end
    local vendors = self.data.factions[faction]
    if not vendors then vendors = {}; self.data.factions[faction] = vendors end
    local v = vendors[npcID]
    if not v then v = { items = {} }; vendors[npcID] = v end
    v.name = info.name or v.name
    if info.mapID and info.wx then
        for _, k in ipairs(POSITION) do v[k] = info[k] end
    end
    for itemID, price in pairs(items) do v.items[itemID] = price end
    v.seen = now
end

function Store:Vendor(faction, npcID)
    local vendors = self.data.factions[faction]
    return vendors and vendors[npcID]
end

-- npcID, vendor pairs for a faction.
function Store:Vendors(faction)
    return pairs(self.data.factions[faction] or {})
end
