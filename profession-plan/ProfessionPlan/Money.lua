-- Make money rows: profit per craft for each recipe that makes an item. Pure Lua.
local _, ns = ...

local Money = {}
ns.Money = Money

-- Copper for one craft's reagents, or nil when one is unpriced.
function Money.CraftCost(recipe, price)
    local total = 0
    for i = 1, #recipe.r, 2 do
        local p = price(recipe.r[i])
        if not p then return nil end
        total = total + p * recipe.r[i + 1]
    end
    return total
end

-- Whether selling `items` is a large share of what the auction house lists: the share
-- (items / listed, math.huge when none are listed) when it is above pct percent, else
-- nil. listed: a number, "none" (the scan missed it) or nil (no data: no warning).
function Money.Flood(items, listed, pct)
    if not pct or pct <= 0 or items <= 0 or listed == nil then return nil end
    local n = listed == "none" and 0 or listed
    local share = n > 0 and items / n or math.huge
    if share * 100 > pct then return share end
end

-- opts = { recipes, cost(itemID), value(recipe) -> what one craft's items fetch or nil,
-- listed(itemID), known(recipe), learn(recipe) -> cost, how, minProfit }. Rows best profit first; unpriced ones last,
-- and only while minProfit is 0.
function Money.Rows(opts)
    local rows = {}
    for _, recipe in ipairs(opts.recipes) do
        if recipe.o and recipe.c and recipe.c > 0 then
            local cost = Money.CraftCost(recipe, opts.cost)
            local value = opts.value(recipe)
            local profit = cost and value and value - cost
            if (profit and profit >= opts.minProfit) or (not profit and opts.minProfit <= 0) then
                local known = opts.known(recipe)
                local learnCost, how
                if not known then learnCost, how = opts.learn(recipe) end
                rows[#rows + 1] = {
                    recipe = recipe, profit = profit, cost = cost, value = value,
                    listed = opts.listed(recipe.o), known = known, learnCost = learnCost, how = how,
                }
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.profit and b.profit then
            if a.profit ~= b.profit then return a.profit > b.profit end
        elseif a.profit or b.profit then
            return a.profit ~= nil
        end
        return a.recipe.n < b.recipe.n
    end)
    return rows
end
