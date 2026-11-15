-- Make money rows: profit per craft for each recipe that makes an item. Pure Lua.
local _, ns = ...

local Money = {}
ns.Money = Money

local AH_CUT = 0.95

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

-- opts = { recipes, cost(itemID), sale(itemID), listed(itemID), known(recipe),
-- learn(recipe) -> cost, how, minProfit }. Rows best profit first; unpriced ones last,
-- and only while minProfit is 0.
function Money.Rows(opts)
    local rows = {}
    for _, recipe in ipairs(opts.recipes) do
        if recipe.o and recipe.c and recipe.c > 0 then
            local cost = Money.CraftCost(recipe, opts.cost)
            local sale = opts.sale(recipe.o)
            local value = sale and sale * AH_CUT * recipe.c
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
