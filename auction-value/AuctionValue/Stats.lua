-- Quantity-weighted price statistics for one item's auctions. Pure Lua.
local _, ns = ...

local Stats = {}
ns.Stats = Stats

-- list: { {unit = copper per item, qty = items}, ... }.
-- Returns {l = lowest, m = weighted median, h = weighted 75th percentile,
-- q = total quantity}, or nil for an empty list. A percentile is the unit price
-- at which the cumulative quantity first reaches p * total.
function Stats.Summarize(list)
    if not list or #list == 0 then return nil end
    local sorted = {}
    local total = 0
    for i, a in ipairs(list) do
        sorted[i] = a
        total = total + a.qty
    end
    table.sort(sorted, function(a, b) return a.unit < b.unit end)
    local function percentile(p)
        local need, cum = p * total, 0
        for _, a in ipairs(sorted) do
            cum = cum + a.qty
            if cum >= need then return a.unit end
        end
        return sorted[#sorted].unit
    end
    return { l = sorted[1].unit, m = percentile(0.5), h = percentile(0.75), q = total }
end
