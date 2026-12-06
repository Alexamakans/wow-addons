-- Make money rows: profit per craft for each recipe that makes an item. Pure Lua.
local _, ns = ...

local Money = {}
ns.Money = Money

-- Copper from typed money such as "1g 50s", "75s", "20c" or "2g5s"; a number alone is
-- silver. nil when it can't be read.
function Money.Parse(text)
    text = (text or ""):lower():gsub("%s+", "")
    if text == "" then return nil end
    if text:match("^%d+%.?%d*$") then return math.floor(tonumber(text) * 100 + 0.5) end
    local total = 0
    local rest = text:gsub("(%d+%.?%d*)([gsc])", function(n, unit)
        total = total + tonumber(n) * ({ g = 10000, s = 100, c = 1 })[unit]
        return ""
    end)
    if rest ~= "" then return nil end
    return math.floor(total + 0.5)
end

-- Copper as typed money Parse reads back, e.g. "1g 50s", "20c" or "0c".
function Money.Text(copper)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end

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
