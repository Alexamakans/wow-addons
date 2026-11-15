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

-- Crafting reagents for skill -------------------------------------------------------------

-- The best way to get one unit of itemID while levelling profession p at `skill`, where
-- a skill point is worth `lambda` copper: buy it, or craft it (its own reagents chosen
-- the same way), whichever has the lower cost - lambda * points. Returns cost, points,
-- made ({ [recipe] = crafts per unit }), or nil when it can't be had.
function Cost:Option(itemID, p, skill, lambda, busy)
    local buy = self.ctx.buy(itemID)
    local bestCost, bestPoints, bestMade = buy, 0, nil
    if self.ctx.craft and not busy[itemID] then
        busy[itemID] = true
        for _, recipe in ipairs(self.ctx.recipesFor(itemID)) do
            if recipe.c and recipe.c > 0 and self.ctx.canCraft(recipe) then
                local c, pts, made = self:Tree(recipe, p, skill, lambda, busy)
                if c then
                    local own = recipe.p == p and ns.Skill.Chance(recipe, skill, 1) or 0
                    c, pts = c / recipe.c, (pts + own) / recipe.c
                    if not bestCost or c - lambda * pts < bestCost - lambda * bestPoints then
                        local unitMade = { [recipe] = 1 / recipe.c }
                        for r, k in pairs(made) do unitMade[r] = (unitMade[r] or 0) + k / recipe.c end
                        bestCost, bestPoints, bestMade = c, pts, unitMade
                    end
                end
            end
        end
        busy[itemID] = nil
    end
    if not bestCost then return nil end
    return bestCost, bestPoints, bestMade
end

-- One craft's reagents chosen by Option: cost, points they give, made. nil if unpriced.
function Cost:Tree(recipe, p, skill, lambda, busy)
    local cost, points, made = 0, 0, {}
    for i = 1, #recipe.r, 2 do
        local id, n = recipe.r[i], recipe.r[i + 1]
        local c, pts, m = self:Option(id, p, skill, lambda, busy)
        if not c then return nil end
        cost, points = cost + c * n, points + pts * n
        for r, k in pairs(m or {}) do made[r] = (made[r] or 0) + k * n end
    end
    return cost, points, made
end

-- One craft of recipe at `skill` (chance = its own chance), crafting the reagents that
-- lower the cost of a skill point: spend, points, made ({ [recipe] = crafts per craft }).
-- Choosing per reagent for the lowest cost / points is a ratio; Dinkelbach's method finds
-- it exactly: pick by cost - lambda * points with lambda the ratio so far, until it
-- stops falling. nil when no reagent of the same profession could be crafted.
function Cost:Bundle(recipe, skill, chance)
    if not self.ctx.craft or not self:HasSkillReagent(recipe) then return nil end
    local lambda, spend, points, made = 0, nil, nil, nil
    for _ = 1, 8 do
        local c, pts, m = self:Tree(recipe, recipe.p, skill, lambda, {})
        if not c then return nil end
        pts = pts + chance
        local ratio = c / pts
        if spend and ratio >= lambda - 1e-6 then break end
        spend, points, made, lambda = c, pts, m, ratio
    end
    return spend, points, made
end

-- Whether some reagent of recipe (any levels down) is made by a recipe of the same
-- profession this character can craft. Cached.
function Cost:HasSkillReagent(recipe, seen)
    if self.skillReagent == nil then self.skillReagent = {} end
    local known = self.skillReagent[recipe]
    if known ~= nil then return known end
    seen = seen or {}
    if seen[recipe] then return false end
    seen[recipe] = true
    local found = false
    for i = 1, #recipe.r, 2 do
        for _, r in ipairs(self.ctx.recipesFor(recipe.r[i])) do
            if self.ctx.canCraft(r) and (r.p == recipe.p or self:HasSkillReagent(r, seen)) then
                found = true
                break
            end
        end
        if found then break end
    end
    self.skillReagent[recipe] = found
    return found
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

-- Where one craft's items are counted as sold: "ah", "vendor" or nil (not counted or
-- no price), by the same choice as Value.
function Cost:SoldTo(recipe, sell)
    sell = sell or self.ctx.sell
    if not recipe.o or sell == "none" then return nil end
    local ah = (sell == "best" or sell == "ah") and self.ctx.sale(recipe.o)
    ah = ah and ah * AH_CUT or 0
    local vendor = (sell == "best" or sell == "vendor") and recipe.v or 0
    if ah <= 0 and vendor <= 0 then return nil end
    return ah > vendor and "ah" or "vendor"
end

-- Adds to `into` the bought items `n` of itemID come down to, crafting what is cheaper
-- to craft. have(itemID) -> units on hand, used up once (track them in `left`).
-- prefer = { [recipe] = true }: reagents made by these recipes are crafted (the route
-- crafts them for skill) even where buying is cheaper.
function Cost:Expand(itemID, n, into, have, left, prefer)
    if left[itemID] == nil then left[itemID] = have(itemID) end
    local use = math.min(left[itemID], n)
    left[itemID] = left[itemID] - use
    n = n - use
    if n <= 0 then return end
    local _, recipe = self:Unit(itemID)
    for _, r in ipairs(prefer and self.ctx.recipesFor(itemID) or {}) do
        if prefer[r] then recipe = r; break end
    end
    if not recipe then
        into[itemID] = (into[itemID] or 0) + n
        return
    end
    local crafts = math.ceil(n / recipe.c)
    for i = 1, #recipe.r, 2 do
        self:Expand(recipe.r[i], recipe.r[i + 1] * crafts, into, have, left, prefer)
    end
end
