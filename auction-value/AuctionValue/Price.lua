-- Price logic over the stored data: price sources (current or 7-day low/median/high)
-- and the unit cost of a reagent. Pure Lua; callers pass the time.
local _, ns = ...

local Price = {}
ns.AHPrice = Price

-- source -> { "cur" or "week", field }. "High" is the quantity-weighted 75th percentile.
local SOURCES = {
    curLow = { "cur", "l" }, curMed = { "cur", "m" }, curHigh = { "cur", "h" },
    weekLow = { "week", "l" }, weekMed = { "week", "m" }, weekHigh = { "week", "h" },
}

-- source: one of the SOURCES keys. Nil when there is no data (seen-only entries have only a low).
function Price.Source(db, group, key, source, now)
    local s = SOURCES[source]
    if not s then return nil end
    local data
    if s[1] == "cur" then
        data = db:Current(group, key)
        if type(data) ~= "table" then return nil end
    else
        data = db:Week(group, key, now)
        if not data then return nil end
    end
    return data[s[2]]
end

-- Cheapest of the vendor price and the chosen source; reagents have no suffixes.
function Price.Unit(db, group, itemID, source, now)
    local vendor = db:Vendor(itemID)
    local ah = Price.Source(db, group, tostring(itemID), source, now)
    if vendor and ah then return math.min(vendor, ah) end
    return vendor or ah
end
