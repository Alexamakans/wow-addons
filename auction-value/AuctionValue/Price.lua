-- Price logic over the stored data: price sources (current or 7-day low/median)
-- and the unit cost of a reagent. Pure Lua; callers pass the time.
local _, ns = ...

local Price = {}
ns.Price = Price

-- source: "curLow", "curMed", "weekLow" or "weekMed". Nil when there is no data.
function Price.Source(db, group, key, source, now)
    if source == "curLow" or source == "curMed" then
        local c = db:Current(group, key)
        if type(c) ~= "table" then return nil end
        if source == "curLow" then return c.l end
        return c.m -- absent for seen-only entries
    end
    local w = db:Week(group, key, now)
    if not w then return nil end
    if source == "weekLow" then return w.l end
    if source == "weekMed" then return w.m end
    return nil
end

-- Cheapest of the vendor price and the chosen source; reagents have no suffixes.
function Price.Unit(db, group, itemID, source, now)
    local vendor = db:Vendor(itemID)
    local ah = Price.Source(db, group, tostring(itemID), source, now)
    if vendor and ah then return math.min(vendor, ah) end
    return vendor or ah
end
