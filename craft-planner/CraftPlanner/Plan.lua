-- Plan: the buy/craft cost tree for one craft of a recipe. Pure Lua: touches no WoW globals.
local _, ns = ...

local Plan = {}
ns.Plan = Plan

local AH_CUT = 0.95

local function avgYield(recipe)
    local avg = ((recipe.qmin or 1) + (recipe.qmax or recipe.qmin or 1)) / 2
    return avg > 0 and avg or 1
end

-- The slot's item: the first accepted item some recipe makes, else the first item.
local function chooseItem(ctx, slot)
    for _, id in ipairs(slot.itemIDs) do
        if ctx.recipeFor(id) then return id end
    end
    return slot.itemIDs[1]
end

-- Cheapest known buy price among the slot's accepted items.
local function buyUnit(ctx, slot)
    local best
    for _, id in ipairs(slot.itemIDs) do
        local p = ctx.buy(id)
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
            local recipe, mine, crafter = ctx.recipeFor(itemID)
            node.recipe, node.mine, node.crafter, node.canCraft = recipe, mine, crafter, recipe ~= nil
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
            node.unit = buyUnit(ctx, slot)
            node.cost = node.unit and node.unit * amount
        end
        rows[#rows + 1] = node
    end
    return rows
end

-- ctx: recipeFor(itemID) -> recipe|nil, mine, crafterName; isCraft(itemID); buy(itemID) -> copper|nil;
-- have(itemID) -> count; maxDepth (default 4). Amounts are per one craft of the top recipe.
function Plan.Build(ctx, slots)
    ctx.maxDepth = ctx.maxDepth or 4
    local rows = buildRows(ctx, slots, 1, 1, {})
    local cost = 0
    for _, row in ipairs(rows) do
        if row.cost == nil then cost = nil; break end
        cost = cost + row.cost
    end
    return { rows = rows, cost = cost, complete = cost ~= nil }
end

local function shortfall(ctx, node, scale)
    local short = math.max(0, node.amount * scale - (node.itemID and ctx.have(node.itemID) or 0))
    if short == 0 then return 0 end
    if node.mode == "buy" then
        return node.unit and short * node.unit
    end
    local avg = avgYield(node.recipe)
    local crafts = math.ceil(short / node.recipe.qmin)
    local total = 0
    for _, child in ipairs(node.children) do
        local part = shortfall(ctx, child, crafts * avg / node.amount)
        if part == nil then return nil end
        total = total + part
    end
    return total
end

-- Copper still to buy for `crafts` crafts of the top recipe after using bags; nil if unknown.
function Plan.ToBuy(ctx, plan, crafts)
    local total = 0
    for _, row in ipairs(plan.rows) do
        local part = shortfall(ctx, row, crafts)
        if part == nil then return nil end
        total = total + part
    end
    return total
end

function Plan.CraftsNeeded(needed, have, qmin)
    return math.ceil(math.max(1, needed - have) / qmin)
end

function Plan.Value(price, qmin, qmax)
    if not price then return nil end
    return price * (qmin + qmax) / 2 * AH_CUT
end
