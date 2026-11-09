-- Price logic over the stored data: price sources (current or 7-day low/median),
-- the keep-or-vendor verdict, and recipe cost and profit. Pure Lua; callers pass
-- the time and the inventory counter.
local _, ns = ...

local Price = {}
ns.Price = Price

local AH_CUT = 0.95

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

-- The AH median, preferring the 7-day one; current if there is no history.
local function median(db, group, key, now)
    return Price.Source(db, group, key, "weekMed", now)
        or Price.Source(db, group, key, "curMed", now)
end

-- Returns nil (no AH data), "ahonly", "ah", diff or "vendor", diff (whole copper).
function Price.Verdict(db, group, key, sellPrice, now)
    local med = median(db, group, key, now)
    if not med then return nil end
    if not sellPrice or sellPrice == 0 then return "ahonly" end
    local ah = med * AH_CUT
    if ah > sellPrice then return "ah", math.floor(ah - sellPrice) end
    return "vendor", math.floor(sellPrice - ah)
end

-- slots: { {itemIDs = {...}, qty = n}, ... }; output: {itemID, qmin, qmax} or nil;
-- have(itemID) -> count. Unknown unit prices stay nil and make the result incomplete.
function Price.Recipe(db, group, slots, output, have, source, now)
    local rows, total, toBuy, complete = {}, 0, 0, true
    for i, slot in ipairs(slots) do
        local unit, best, owned = nil, slot.itemIDs[1], 0
        for _, id in ipairs(slot.itemIDs) do
            owned = owned + (have(id) or 0)
            local u = Price.Unit(db, group, id, source, now)
            if u and (not unit or u < unit) then unit, best = u, id end
        end
        local cost
        if unit then
            cost = unit * slot.qty
            total = total + cost
            toBuy = toBuy + math.max(0, slot.qty - owned) * unit
        else
            complete = false
        end
        rows[i] = { itemID = best, qty = slot.qty, have = owned, unit = unit, cost = cost }
    end
    local result = { rows = rows, complete = complete }
    if complete then result.total, result.toBuy = total, toBuy end
    if output then
        local p = Price.Source(db, group, tostring(output[1]), source, now)
        if p then result.value = p * (output[2] + output[3]) / 2 * AH_CUT end
    end
    if result.value and result.total then result.profit = result.value - result.total end
    return result
end
