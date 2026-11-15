-- The leveling planner. Pure Lua.
--
-- Plan.Route(opts) finds the cheapest sequence of recipes from opts.from to opts.to.
-- Every skill point is made by one recipe; the expected crafts for a point are
-- 1 / chance. Point by point, it keeps for each recipe the cheapest way to have made the
-- last point with that recipe: either carrying on with it, or switching to it from the
-- cheapest recipe overall. Switching costs the recipe's learn cost when it isn't known
-- (plus 1 copper, so equal routes don't hop back and forth). The shown total charges
-- each learn cost once.
--
-- opts = {
--   recipes  = list of recipes (see RecipeData.lua),
--   from, to = skill,
--   maxRank  = the character's current skill cap (75 means Journeyman isn't trained),
--   price    = fn(itemID) -> copper per unit, or nil,
--   info     = fn(recipe) -> nil when the route may not use it, else
--              { known = bool, cost = learn cost or nil, how = "train"|"item", learn = skill },
--   rankCost = fn(cap) -> copper for the rank that lifts cap, or nil,
-- }
-- Returns { steps, total, stuck, unknownCost } or nil, "noprice" when no recipe that
-- could be used has all its reagents priced. Steps:
--   { kind = "craft", recipe, from, to, crafts, cost, color, info }
--   { kind = "learn", recipe, cost, how, info }
--   { kind = "rank", cap, name, cost }
local _, ns = ...

local Plan = {}
ns.Plan = Plan

local INF = math.huge
local SWITCH = 1

local function craftCost(recipe, price)
    local total = 0
    for i = 1, #recipe.r, 2 do
        local p = price(recipe.r[i])
        if not p then return nil end
        total = total + p * recipe.r[i + 1]
    end
    return total
end

local function rankAt(skill)
    for _, r in ipairs(ns.RANKS or {}) do
        if r.cap == skill then return r end
    end
end

function Plan.Route(opts)
    local Skill = ns.Skill
    local from, to = math.max(1, opts.from), opts.to

    -- The recipes the route may use, with their craft cost.
    local usable, anyUsable = {}, false
    for _, recipe in ipairs(opts.recipes) do
        local info = opts.info(recipe)
        if info and recipe.g > from and #recipe.r > 0 then
            anyUsable = true
            local cost = craftCost(recipe, opts.price)
            if cost then
                usable[#usable + 1] = { recipe = recipe, info = info, cost = cost,
                    switch = SWITCH + ((not info.known and info.cost) or 0) }
            end
        end
    end
    local result = { steps = {}, total = 0 }
    if from >= to then return result end
    if #usable == 0 and anyUsable then return nil, "noprice" end

    -- back[s][i] = the index made the point before s->s+1 when s+1 was reached with i,
    -- 0 when it is the first point.
    local cur, back, minIndex = {}, {}, {}
    for i = 1, #usable do cur[i] = INF end
    local minCost, minAt = 0, 0
    local reached = from
    for s = from, to - 1 do
        local nextCost, b = {}, {}
        local bestCost, bestAt = INF, nil
        for i, u in ipairs(usable) do
            local chance = Skill.Chance(u.recipe, s, u.info.learn)
            local c = INF
            if chance > 0 then
                local point = u.cost / chance
                local keep = cur[i] + point
                local switch = minCost + u.switch + point
                if keep <= switch then
                    c, b[i] = keep, i
                else
                    c, b[i] = switch, minAt
                end
            end
            nextCost[i] = c
            if c < bestCost then bestCost, bestAt = c, i end
        end
        if not bestAt then break end
        cur, back[s], minIndex[s + 1] = nextCost, b, bestAt
        minCost, minAt = bestCost, bestAt
        reached = s + 1
    end
    if reached < to then result.stuck = reached end
    if reached == from then return result end

    -- Which recipe made each point, from the last one back.
    local used = {}
    local i = minIndex[reached]
    for s = reached - 1, from, -1 do
        used[s] = i
        i = back[s][i]
    end

    -- Group the points into steps, with learn and rank steps in between.
    local learned, total = {}, 0
    local step
    for s = from, reached - 1 do
        local u = usable[used[s]]
        local rank = rankAt(s)
        if rank and (opts.maxRank or 0) <= s then
            local cost = opts.rankCost(s)
            if not cost then result.unknownCost = true end
            result.steps[#result.steps + 1] = { kind = "rank", cap = s, name = rank.name, cost = cost }
            total = total + (cost or 0)
            step = nil
        end
        if not (step and step.recipe == u.recipe) then
            if not u.info.known and not learned[u.recipe] then
                learned[u.recipe] = true
                if not u.info.cost then result.unknownCost = true end
                result.steps[#result.steps + 1] = { kind = "learn", recipe = u.recipe, cost = u.info.cost,
                    how = u.info.how, info = u.info }
                total = total + (u.info.cost or 0)
            end
            step = { kind = "craft", recipe = u.recipe, info = u.info, from = s, to = s, expected = 0,
                unit = u.cost, color = Skill.Color(u.recipe, s) }
            result.steps[#result.steps + 1] = step
        end
        step.to = s + 1
        step.expected = step.expected + 1 / Skill.Chance(u.recipe, s, u.info.learn)
    end
    for _, st in ipairs(result.steps) do
        if st.kind == "craft" then
            st.crafts = math.ceil(st.expected - 1e-9)
            st.cost = st.crafts * st.unit
            total = total + st.cost
        end
    end
    result.total = total
    return result
end
