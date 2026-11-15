-- Offline tests for ProfessionPlan. Run: luajit tests/run.lua (from profession-plan/)
-- Skill, Plan and Money are pure; the window and the captures need the real client.
local failures, passed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end
local function near(a, b, msg)
    if type(a) ~= "number" or math.abs(a - b) > 1e-9 then
        error((msg or "") .. " expected " .. b .. ", got " .. tostring(a), 2)
    end
end

local function load(...)
    local ns = {}
    CreateFrame = CreateFrame or function() return { RegisterEvent = function() end, SetScript = function() end } end
    assert(loadfile("ProfessionPlan/Common.lua"))("ProfessionPlan", ns)
    for _, file in ipairs({ ... }) do
        assert(loadfile("ProfessionPlan/" .. file .. ".lua"))("ProfessionPlan", ns)
    end
    return ns
end

-- Recipe data -----------------------------------------------------------------------

test("data: every recipe is well formed and indexed by profession", function()
    local ns = load("Core", "RecipeData", "Data")
    local profs = {}
    for _, p in ipairs(ns.PROFESSIONS) do profs[p.id] = true end
    local n = 0
    for id, r in pairs(ns.RecipeData) do
        n = n + 1
        assert(profs[r.p], "profession of " .. id)
        assert(r.y <= r.g, "yellow <= grey for " .. id)
        assert(#r.r % 2 == 0, "reagent pairs for " .. id)
    end
    assert(n > 1000, "recipes loaded")
    local list = ns.Data.ForProf(197)
    assert(#list > 100)
    for i = 2, #list do assert(list[i - 1].y <= list[i].y, "sorted by yellow") end
    eq(ns.Data.Get(2403).id, 2403)
    eq(ns.Data.ByName(197, "Gray Woolen Robe").id, 2403)
end)

-- Skill -------------------------------------------------------------------------------

test("skill: chance and colour", function()
    local S = load("Skill").Skill
    local r = { y = 100, g = 140 }
    eq(S.Chance(r, 90, 80), 1, "orange")
    eq(S.Chance(r, 79, 80), 0, "below learn skill")
    near(S.Chance(r, 120, 80), 0.5, "halfway yellow-grey")
    eq(S.Chance(r, 140, 80), 0, "grey")
    eq(S.Color(r, 90), "orange"); eq(S.Color(r, 100), "yellow")
    eq(S.Color(r, 119), "yellow"); eq(S.Color(r, 120), "green"); eq(S.Color(r, 140), "grey")
    eq(S.Chance({ y = 50, g = 50 }, 49, 1), 1, "yellow == grey")
end)

test("skill: learn skill from trainer, recipe item, else estimate", function()
    local S = load("Skill").Skill
    eq(S.LearnSkill({ y = 100, l = 80 }, 75), 75)
    eq(S.LearnSkill({ y = 100, l = 80 }), 80)
    local s, est = S.LearnSkill({ y = 90, g = 130 })
    eq(s, 50); eq(est, true)
    eq((S.LearnSkill({ y = 25, g = 50 })), 1)
end)

-- Planner -----------------------------------------------------------------------------

-- Fake recipes over items priced by `prices`. info(r) -> the usable info, or nil.
local function plan(recipes, from, to, extra)
    local P = load("Core", "Skill", "Plan").Plan
    local prices = extra and extra.prices or { [1] = 10, [2] = 30, [3] = 1000 }
    local opts = {
        recipes = recipes, from = from, to = to, maxRank = extra and extra.maxRank or 300,
        price = function(id) return prices[id] end,
        info = function(r)
            if r.unusable then return nil end
            return { known = r.known, cost = r.cost, how = r.how or "train", learn = r.learn or 1 }
        end,
        rankCost = function(cap) return extra and extra.rankCost or 500 end,
    }
    return P.Route(opts)
end

local function crafts(route)
    local list = {}
    for _, s in ipairs(route.steps) do
        if s.kind == "craft" then list[#list + 1] = s.recipe.n .. " " .. s.from .. "-" .. s.to end
    end
    return table.concat(list, ", ")
end

local function count(route, kind)
    local n = 0
    for _, s in ipairs(route.steps) do if s.kind == kind then n = n + 1 end end
    return n
end

test("plan: cheaper recipe, then switches when it goes grey", function()
    local cheap = { n = "Cheap", y = 1, g = 10, r = { 1, 1 }, known = true }
    local dear = { n = "Dear", y = 1, g = 30, r = { 2, 1 }, known = true }
    local route = plan({ cheap, dear }, 1, 20)
    -- Cheap: 10c a craft but its chance drops (10-s)/9; dearer 30c stays orange-ish.
    -- At s where 10 / ((10-s)/9) > 30/((30-s)/29) the route moves to Dear.
    assert(crafts(route):find("^Cheap 1%-"), crafts(route))
    assert(crafts(route):find("Dear %d+%-20$"), crafts(route))
    eq(route.stuck, nil)
end)

test("plan: a known recipe beats a cheaper one whose learn cost outweighs the saving", function()
    local known = { n = "Known", y = 50, g = 60, r = { 2, 1 }, known = true }
    local learnable = { n = "New", y = 50, g = 60, r = { 1, 1 }, known = false, cost = 10000 }
    eq(crafts(plan({ known, learnable }, 1, 10)), "Known 1-10")
    learnable.cost = 50
    local route = plan({ known, learnable }, 1, 10)
    eq(crafts(route), "New 1-10")
    eq(count(route, "learn"), 1)
    eq(route.total, 50 + 9 * 10)
end)

test("plan: learn cost charged once even when a recipe is used twice", function()
    local a = { n = "A", y = 290, g = 300, r = { 1, 1 }, known = false, cost = 5 }
    local route = plan({ a }, 70, 80, { maxRank = 75, rankCost = 7 })
    eq(count(route, "learn"), 1)
    eq(count(route, "rank"), 1, "rank step at 75")
    eq(route.total, 5 + 7 + 10 * 10)
    eq(crafts(route), "A 70-75, A 75-80")
end)

test("plan: no rank step when the rank is already trained", function()
    local a = { n = "A", y = 1, g = 300, r = { 1, 1 }, known = true }
    eq(count(plan({ a }, 70, 80, { maxRank = 150 }), "rank"), 0)
end)

test("plan: respects learn skill, grey and unusable recipes", function()
    local early = { n = "Early", y = 1, g = 20, r = { 2, 1 }, known = true }
    local later = { n = "Later", y = 100, g = 200, r = { 1, 1 }, known = true, learn = 15 }
    local banned = { n = "Banned", y = 100, g = 200, r = { 1, 1 }, known = true, unusable = true }
    local route = plan({ early, later, banned }, 10, 20)
    eq(crafts(route), "Early 10-15, Later 15-20")
end)

test("plan: empty, stuck and unpriced routes", function()
    local a = { n = "A", y = 1, g = 15, r = { 1, 1 }, known = true }
    eq(#plan({ a }, 20, 20).steps, 0, "from >= to")
    eq(plan({ a }, 10, 20).stuck, 15, "nothing after grey")
    local route, why = plan({ a }, 1, 10, { prices = {} })
    eq(route, nil); eq(why, "noprice")
end)

test("plan: craft counts follow the skill-up chance", function()
    local a = { n = "A", y = 1, g = 3, r = { 1, 1 }, known = true }
    -- s=1: chance 1, s=2: chance 0.5 -> 1 + 2 = 3 crafts.
    local route = plan({ a }, 1, 3)
    eq(route.steps[1].crafts, 3)
    eq(route.steps[1].cost, 30)
end)

-- Make money --------------------------------------------------------------------------

test("money: profit per craft, sort, enchants and the minimum", function()
    local M = load("Money").Money
    local recipes = {
        { n = "Pair", o = 100, c = 2, r = { 1, 2 } },       -- 2 * 50 * .95 - 20 = 75
        { n = "Single", o = 101, c = 1, r = { 1, 1 } },     -- 30 * .95 - 10 = 18.5
        { n = "Unpriced", o = 102, c = 1, r = { 1, 1 } },
        { n = "Enchant", r = { 1, 1 } },
    }
    local sale = { [100] = 50, [101] = 30 }
    local opts = {
        recipes = recipes,
        cost = function(id) return id == 1 and 10 or nil end,
        sale = function(id) return sale[id] end,
        listed = function(id) return id == 100 and 7 or "none" end,
        known = function() return true end,
        learn = function() return nil end,
        minProfit = 0,
    }
    local rows = M.Rows(opts)
    eq(#rows, 3)
    eq(rows[1].recipe.n, "Pair"); near(rows[1].profit, 75); eq(rows[1].listed, 7)
    eq(rows[2].recipe.n, "Single"); near(rows[2].profit, 18.5)
    eq(rows[3].recipe.n, "Unpriced"); eq(rows[3].profit, nil)
    opts.minProfit = 20
    rows = M.Rows(opts)
    eq(#rows, 1); eq(rows[1].recipe.n, "Pair")
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
