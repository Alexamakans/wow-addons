-- Plan: the buy/craft cost tree for one craft of a recipe. Pure Lua: touches no WoW globals.
local _, ns = ...

local Plan = {}
ns.Plan = Plan

local EPS = 1e-9 -- float noise allowed below a whole number before rounding up

-- The average items one craft of `recipe` makes; always positive, so dividing by it is safe.
function Plan.AvgYield(recipe)
    local avg = ((recipe.qmin or 1) + (recipe.qmax or recipe.qmin or 1)) / 2
    return avg > 0 and avg or 1
end

-- The fewest items one craft makes; at least 1, so dividing by it is always safe.
function Plan.MinYield(qmin)
    return math.max(1, qmin or 1)
end

-- Whole number of `x`, rounding up but ignoring float noise (9.000000000000002 is 9).
function Plan.Ceil(x)
    return math.ceil(x - EPS)
end

local avgYield, minYield, ceil = Plan.AvgYield, Plan.MinYield, Plan.Ceil

-- The slot's item: the first accepted item some recipe makes, else the first item.
local function chooseItem(ctx, slot)
    for _, id in ipairs(slot.itemIDs) do
        if ctx.recipeFor(id) then return id end
    end
    return slot.itemIDs[1]
end

-- Cheapest known unit buy price, for buying amount, among the slot's accepted items.
local function buyUnit(ctx, slot, amount)
    local best
    for _, id in ipairs(slot.itemIDs) do
        local p = ctx.buy(id, amount)
        if p and (not best or p < best) then best = p end
    end
    return best
end

local build

-- mult = how many of each slot's quantity are needed (parent amount / parent yield).
local function buildRows(ctx, slots, mult, depth, path)
    local rows = {}
    for _, slot in ipairs(slots) do
        local itemID = chooseItem(ctx, slot)
        local amount = mult * slot.qty
        local node = { itemID = itemID, amount = amount, depth = depth, mode = "buy" }
        if itemID then
            local recipe, mine, crafter, crafterGuid = ctx.recipeFor(itemID)
            node.recipe, node.mine, node.crafter, node.canCraft = recipe, mine, crafter, recipe ~= nil
            node.crafterGuid = crafterGuid
            if recipe and ctx.isCraft(itemID) and not path[itemID] and depth <= ctx.maxDepth then
                node.mode = "craft"
                path[itemID] = true
                node.children = buildRows(ctx, recipe.slots, amount / avgYield(recipe), depth + 1, path)
                path[itemID] = nil
                local sum = 0
                for _, child in ipairs(node.children) do
                    if child.cost == nil then sum = nil; break end
                    sum = sum + child.cost
                end
                node.cost = sum
                node.unit = sum and sum / amount
            end
        end
        if node.mode == "buy" then
            node.unit = buyUnit(ctx, slot, amount)
            node.cost = node.unit and node.unit * amount
        end
        rows[#rows + 1] = node
    end
    return rows
end

-- ctx: recipeFor(itemID) -> recipe|nil, mine, crafterName, crafterGuid; isCraft(itemID); buy(itemID) -> copper|nil;
-- have(itemID) -> count; maxDepth (default 4); output: the top recipe's item, if known, so a
-- reagent made from it is priced as buy. Amounts are per one craft of the top recipe.
function Plan.Build(ctx, slots)
    ctx.maxDepth = ctx.maxDepth or 4
    local path = {}
    if ctx.output then path[ctx.output] = true end
    local rows = buildRows(ctx, slots, 1, 1, path)
    local cost = 0
    for _, row in ipairs(rows) do
        if row.cost == nil then cost = nil; break end
        cost = cost + row.cost
    end
    return { rows = rows, cost = cost, complete = cost ~= nil }
end

-- Copper to buy for `node` at `scale` times its per-craft amount, after bags; nil if unknown.
-- Bags are used first; a crafted remainder is made in whole crafts, which recurses into its
-- reagents. `stock` is what's left in bags, shared by the whole walk, so an item used in one
-- branch (or level) isn't counted again in another. visit(node, crafts), when given, sees
-- every craftable node reached with its crafts; onBuy(node, short), when given, sees every node
-- bought for the `short` items bags don't cover.
local function shortfall(ctx, stock, node, scale, visit, onBuy)
    local need, short = node.amount * scale, 0
    if node.itemID then
        local left = stock[node.itemID]
        if left == nil then left = ctx.have(node.itemID) or 0 end
        local used = math.min(left, need)
        stock[node.itemID] = left - used
        short = need - used
    else
        short = need
    end
    if short <= EPS then return 0 end
    local crafts = node.recipe and ceil(short / minYield(node.recipe.qmin))
    if node.mode == "buy" then
        -- Priced as bought, but a craftable one still reports the crafts it would take.
        if visit and crafts then visit(node, crafts) end
        if onBuy then onBuy(node, short) end
        return node.unit and short * node.unit
    end
    if visit then visit(node, crafts) end
    local avg = avgYield(node.recipe)
    local total = 0
    for _, child in ipairs(node.children) do
        local part = shortfall(ctx, stock, child, crafts * avg / node.amount, visit, onBuy)
        total = (total and part) and total + part or nil
    end
    return total
end

local function walk(ctx, plan, crafts, visit, onBuy)
    local stock, total = {}, 0
    for _, row in ipairs(plan.rows) do
        local part = shortfall(ctx, stock, row, crafts, visit, onBuy)
        total = (total and part) and total + part or nil
    end
    return total
end

-- The merged to-buy rows, and whether any bought node had no item (so its cost is unknown).
local function buyRows(ctx, plan, crafts)
    local byItem, list, unknown = {}, {}, false
    walk(ctx, plan, crafts, nil, function(node, short)
        if not node.itemID then unknown = true; return end
        local row = byItem[node.itemID]
        if not row then
            row = { itemID = node.itemID, amount = 0, cost = 0 }
            byItem[node.itemID] = row
            list[#list + 1] = row
        end
        row.amount = row.amount + short
        row.cost = (row.cost and node.unit) and row.cost + short * node.unit or nil
        row.unit = row.unit or node.unit
    end)
    if ctx.costFor then
        for _, row in ipairs(list) do
            local cost, available = ctx.costFor(row.itemID, row.amount)
            if type(cost) == "number" then
                row.available = available
                -- The ladder may list fewer than needed: the rest at the unit price.
                if type(available) == "number" and available < row.amount then
                    row.cost = row.unit and cost + (row.amount - available) * row.unit
                else
                    row.cost = cost
                end
            end
        end
    end
    for _, row in ipairs(list) do row.unit = nil end
    table.sort(list, function(a, b)
        if (a.cost == nil) ~= (b.cost == nil) then return a.cost ~= nil end
        if a.cost ~= b.cost then return a.cost > b.cost end
        return a.itemID < b.itemID
    end)
    return list, unknown
end

-- What to buy for `crafts` crafts after bags, one row per item merged across the plan:
-- { itemID, amount, cost|nil, available|nil }, cost nil when unknown. A row costs
-- ctx.costFor(itemID, amount) (the real ladder price) when ctx has it and it returns a number,
-- plus the items the ladder lacks at the unit price; else unit price x amount. Highest cost
-- first, unknown cost last, ties by itemID.
function Plan.ToBuyList(ctx, plan, crafts)
    return (buyRows(ctx, plan, crafts))
end

-- Copper still to buy for `crafts` crafts of the top recipe after using bags: the sum of
-- ToBuyList's costs; nil if any is unknown.
function Plan.ToBuy(ctx, plan, crafts)
    local list, unknown = buyRows(ctx, plan, crafts)
    if unknown then return nil end
    local total = 0
    for _, row in ipairs(list) do
        if row.cost == nil then return nil end
        total = total + row.cost
    end
    return total
end

-- Whole crafts of the craftable `node` (a node of `plan`, set to craft or buy) that `crafts`
-- crafts of the top recipe need, by the same shortfall as ToBuy; 0 when bags cover it.
function Plan.CraftsFor(ctx, plan, node, crafts)
    local found = 0
    walk(ctx, plan, crafts, function(n, c)
        if n == node then found = c end
    end)
    return found
end

function Plan.CraftsNeeded(needed, have, qmin)
    return ceil(math.max(1, needed - have) / minYield(qmin))
end

function Plan.Value(price, qmin, qmax)
    if not price then return nil end
    qmin = minYield(qmin)
    return price * (qmin + math.max(qmin, qmax or qmin)) / 2
end

-- Cost, value and profit per crafted item and for `crafts` crafts. costPerCraft is the plan's
-- cost, price the item's net sell price per item, after any AH cut (nil when unknown); a
-- craft yields qmin–qmax, counted at the average. Unknown parts are nil.
function Plan.Summary(costPerCraft, price, qmin, qmax, crafts)
    qmin = minYield(qmin)
    local yield = (qmin + math.max(qmin, qmax or qmin)) / 2
    local function row(cost, value)
        return { cost = cost, value = value, profit = cost and value and value - cost }
    end
    local each = row(costPerCraft and costPerCraft / yield, price)
    local total = row(costPerCraft and costPerCraft * crafts, each.value and each.value * yield * crafts)
    return { items = yield * crafts, each = each, total = total }
end
