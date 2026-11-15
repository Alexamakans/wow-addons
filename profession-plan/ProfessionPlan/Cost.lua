-- What reagents cost and what crafted items fetch. Pure Lua: the game comes in through ctx.
--
-- A reagent costs the cheaper of buying it and crafting it (when ctx.craft is on and the
-- character can craft it), its own reagents priced the same way, any number of levels
-- down. A recipe that would need its own output prices that output as bought.
--
-- ctx = {
--   buy        = fn(itemID) -> copper per unit, or nil,
--   recipesFor = fn(itemID) -> list of recipes that make it,
--   canCraft   = fn(recipe) -> bool,
--   craft      = bool: craft reagents when cheaper,
--   sale       = fn(itemID) -> auction price per unit, or nil,
--   sell       = "best" | "ah" | "vendor" | "none": what a crafted item is counted as,
-- }
local _, ns = ...

local Cost = {}
ns.Cost = Cost
Cost.__index = Cost

local AH_CUT = 0.95

function Cost.New(ctx)
    return setmetatable({ ctx = ctx, units = {}, via = {}, busy = {} }, Cost)
end

-- Copper per unit, and the recipe when crafting is cheaper (nil when bought).
function Cost:Unit(itemID)
    if self.units[itemID] ~= nil then
        return self.units[itemID] or nil, self.via[itemID]
    end
    local best = self.ctx.buy(itemID)
    local via
    if self.ctx.craft and not self.busy[itemID] then
        self.busy[itemID] = true
        for _, recipe in ipairs(self.ctx.recipesFor(itemID)) do
            if recipe.c and recipe.c > 0 and self.ctx.canCraft(recipe) then
                local per = self:Craft(recipe)
                per = per and per / recipe.c
                if per and (not best or per < best) then best, via = per, recipe end
            end
        end
        self.busy[itemID] = nil
    end
    if not next(self.busy) then
        -- Only cache answers made with nothing in progress: a price found while an
        -- outer item is busy may have had to buy what it could otherwise craft.
        self.units[itemID], self.via[itemID] = best or false, via
    end
    return best, via
end

-- Copper for one craft's reagents, or nil when one has no price.
function Cost:Craft(recipe)
    local total = 0
    for i = 1, #recipe.r, 2 do
        local p = self:Unit(recipe.r[i])
        if not p then return nil end
        total = total + p * recipe.r[i + 1]
    end
    return total
end

-- What one craft's items fetch: the auction price after the cut, the vendor price (v),
-- or the better of the two, by ctx.sell. 0 when they aren't counted or have no price.
function Cost:Value(recipe, sell)
    sell = sell or self.ctx.sell
    if not recipe.o or sell == "none" then return 0 end
    local ah = (sell == "best" or sell == "ah") and self.ctx.sale(recipe.o)
    ah = ah and ah * AH_CUT or 0
    local vendor = (sell == "best" or sell == "vendor") and recipe.v or 0
    return math.max(ah, vendor) * (recipe.c or 1)
end

-- Adds to `into` the bought items `n` of itemID come down to, crafting what is cheaper
-- to craft. have(itemID) -> units on hand, used up once (track them in `left`).
function Cost:Expand(itemID, n, into, have, left)
    if left[itemID] == nil then left[itemID] = have(itemID) end
    local use = math.min(left[itemID], n)
    left[itemID] = left[itemID] - use
    n = n - use
    if n <= 0 then return end
    local _, recipe = self:Unit(itemID)
    if not recipe then
        into[itemID] = (into[itemID] or 0) + n
        return
    end
    local crafts = math.ceil(n / recipe.c)
    for i = 1, #recipe.r, 2 do
        self:Expand(recipe.r[i], recipe.r[i + 1] * crafts, into, have, left)
    end
end
