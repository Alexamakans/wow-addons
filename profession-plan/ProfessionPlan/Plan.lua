-- The leveling planner. Pure Lua.
--
-- Plan.Route(opts) finds the cheapest sequence of recipes from opts.from to opts.to:
-- cheapest net of what the crafted items fetch, when opts.value is given.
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
--   value    = fn(recipe) -> what one craft's items fetch (optional, default 0),
--   bundle   = fn(recipe, skill, chance) -> spend, points, made (optional): one craft
--              with the reagents it crafts itself, when some of them can give skill too.
--              spend = copper per craft, points = expected skill points per craft (the
--              recipe's chance plus its crafted reagents'), made = { [recipe] = crafts
--              per craft } of those reagents. nil: the recipe alone (price, chance).
--   perCraft = copper added to every craft when choosing (optional, default 1): makes
--              routes with fewer crafts win; a craft that sells for more than it costs
--              counts as free, not as a gain, so the route doesn't grind for profit,
--   info     = fn(recipe) -> nil when the route may not use it, else
--              { known = bool, cost = learn cost or nil, how = "train"|"item", learn = skill },
--   rankCost = fn(cap) -> copper for the rank that lifts cap, or nil,
-- }
-- Returns { steps, total, spend, sales, stuck, unknownCost } or nil, "noprice" when no
-- recipe that could be used has all its reagents priced. total = spend - sales, where
-- spend is reagents, learn costs and ranks. Steps:
--   { kind = "craft", recipe, from, to, crafts, cost (net), spend, sales, color, info,
--     made = { { recipe, crafts }, ... } reagents crafted along the way, for skill }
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
                local value = opts.value and opts.value(recipe) or 0
                usable[#usable + 1] = { recipe = recipe, info = info,
                    spend = cost, value = value,
                    switch = SWITCH + ((not info.known and info.cost) or 0) }
            end
        end
    end
    local perCraft = math.max(1, opts.perCraft or 1) -- at least 1c, to break ties

    -- One craft of u at skill s: what it costs, its expected points and the reagents
    -- crafted for it. With them comes the cost of a point, for choosing: a craft that
    -- sells for more than it costs counts as free, and each craft adds perCraft.
    local function at(u, s)
        local chance = Skill.Chance(u.recipe, s, u.info.learn)
        if chance <= 0 then return nil end
        local spend, points, made = u.spend, chance, nil
        if opts.bundle then
            local bs, bp, bm = opts.bundle(u.recipe, s, chance)
            if bs then spend, points, made = bs, bp, bm end
        end
        local crafts = 1
        for _, n in pairs(made or {}) do crafts = crafts + n end
        local point = (math.max(0, spend - u.value) + perCraft * crafts) / points
        return point, spend, points, made
    end

    -- Every early return carries the totals the window sums.
    local result = { steps = {}, total = 0, spend = 0, sales = 0 }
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
            local point = at(u, s)
            local c = INF
            if point then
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

    -- Group the points into steps, with rank steps in between (learn steps are added
    -- from the craft steps by Plan.Learns, below).
    local spend, sales = 0, 0
    local step
    for s = from, reached - 1 do
        local u = usable[used[s]]
        local rank = rankAt(s)
        if rank and (opts.maxRank or 0) <= s then
            local cost = opts.rankCost(s)
            result.steps[#result.steps + 1] = { kind = "rank", cap = s, name = rank.name, cost = cost }
            spend = spend + (cost or 0)
            step = nil
        end
        if not (step and step.recipe == u.recipe) then
            step = { kind = "craft", recipe = u.recipe, info = u.info, from = s, to = s, expected = 0,
                spendSum = 0, madeSum = {}, value = u.value, color = Skill.Color(u.recipe, s) }
            result.steps[#result.steps + 1] = step
        end
        step.to = s + 1
        local _, pSpend, points, made = at(u, s)
        local n = 1 / points -- crafts for this point
        step.expected = step.expected + n
        step.spendSum = step.spendSum + pSpend * n
        for r, k in pairs(made or {}) do step.madeSum[r] = (step.madeSum[r] or 0) + k * n end
    end
    for _, st in ipairs(result.steps) do
        if st.kind == "craft" then
            -- Whole crafts: scale what the expected crafts spend up to the rounded count.
            st.crafts = math.ceil(st.expected - 1e-9)
            local scale = st.crafts / st.expected
            st.spend, st.sales = st.spendSum * scale, st.crafts * st.value
            st.cost = st.spend - st.sales
            st.made = {}
            for r, k in pairs(st.madeSum) do
                st.made[#st.made + 1] = { recipe = r, crafts = math.ceil(k * scale - 1e-9) }
            end
            table.sort(st.made, function(a, b) return a.recipe.n < b.recipe.n end)
            st.spendSum, st.madeSum = nil, nil
            spend, sales = spend + st.spend, sales + st.sales
        end
    end
    result.spend, result.sales, result.total = spend, sales, spend - sales
    return Plan.Learns(result, function(recipe) return false end)
end

-- The route with a learn step before the first craft of each recipe not known yet,
-- from that craft step's info (cost, how), and spend and total paying for them. Any
-- learn steps it had are replaced, so a locked route stops asking to learn what the
-- character has learned since. known(recipe) -> whether the character knows it now
-- (a craft step's info.known counts too).
function Plan.Learns(route, known)
    local steps, seen, spend, unknown = {}, {}, route.spend, nil
    for _, st in ipairs(route.steps) do
        if st.kind == "learn" then
            spend = spend - (st.cost or 0)
        else
            if st.kind == "craft" and not seen[st.recipe] then
                seen[st.recipe] = true
                if not (st.info.known or known(st.recipe)) then
                    steps[#steps + 1] = { kind = "learn", recipe = st.recipe, cost = st.info.cost,
                        how = st.info.how, info = st.info }
                    spend = spend + (st.info.cost or 0)
                    if not st.info.cost then unknown = true end
                end
            end
            if st.kind == "rank" and not st.cost then unknown = true end
            steps[#steps + 1] = st
        end
    end
    route.steps, route.spend, route.unknownCost = steps, spend, unknown
    route.total = spend - route.sales
    return route
end

-- A route as saved data, for a locked plan: each step's recipe (and the recipes it
-- crafts along the way) kept as its id, the rest copied. Learn steps aren't kept:
-- Plan.Learns adds them back for what is still unknown.
local function copy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = type(v) == "table" and copy(v) or v end
    return out
end

function Plan.Freeze(route)
    local saved = copy(route)
    saved.steps = {}
    for _, s in ipairs(route.steps) do
        if s.kind == "learn" then
            saved.spend = saved.spend - (s.cost or 0)
            saved.total = saved.total - (s.cost or 0)
        else
            local st = copy(s)
            st.recipe = s.recipe and s.recipe.id
            if s.made then
                st.made = {}
                for j, m in ipairs(s.made) do st.made[j] = { recipe = m.recipe.id, crafts = m.crafts } end
            end
            saved.steps[#saved.steps + 1] = st
        end
    end
    return saved
end

-- A saved route back, its recipes looked up with get(id). Nil when one is gone.
function Plan.Thaw(saved, get)
    local route = copy(saved)
    for _, st in ipairs(route.steps or {}) do
        if st.recipe then
            st.recipe = get(st.recipe)
            if not st.recipe then return nil end
        end
        for _, m in ipairs(st.made or {}) do
            m.recipe = get(m.recipe)
            if not m.recipe then return nil end
        end
    end
    return route
end
