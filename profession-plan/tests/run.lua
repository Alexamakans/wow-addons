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

test("data: PlannerInfo turns a recipe into CraftPlanner's form", function()
    local ns = load("Core", "RecipeData", "Data")
    local info = ns.Data.PlannerInfo(ns.Data.Get(2149)) -- Handstitched Leather Boots
    eq(info.output, 2302); eq(info.qmin, 1); eq(info.qmax, 1); eq(info.skillLine, 165)
    eq(#info.slots, 2)
    eq(info.slots[1].itemIDs[1], 2318); eq(info.slots[1].qty, 2)
    eq(info.slots[2].itemIDs[1], 2320); eq(info.slots[2].qty, 1)
    eq(ns.Data.PlannerInfo({ p = 333, r = {} }), nil) -- an enchant makes no item
end)

test("money: typed amounts read as copper, and back", function()
    local ns = load("Money")
    local P, T = ns.Money.Parse, ns.Money.Text
    eq(P("1g 50s"), 15000); eq(P("75s"), 7500); eq(P("20c"), 20); eq(P("2g5s"), 20500)
    eq(P("75"), 7500); eq(P("0"), 0); eq(P(" 1G 2S 3C "), 10203)
    eq(P(""), nil); eq(P("abc"), nil); eq(P("5x"), nil)
    eq(T(15000), "1g 50s"); eq(T(20), "20c"); eq(T(0), "0c")
    for _, v in ipairs({ 0, 7, 150, 10203, 100000 }) do eq(P(T(v)), v) end
end)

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

test("plan: empty routes still have totals the window can sum", function()
    local route = plan({}, 300, 300)
    eq(#route.steps, 0); eq(route.spend, 0); eq(route.sales, 0)
    -- Stuck at the start: no recipe can be used at all.
    route = plan({ { n = "R", y = 1, g = 10, r = { 1, 1 }, unusable = true } }, 1, 75)
    eq(route.stuck, 1); eq(route.spend, 0); eq(route.sales, 0)
end)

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

test("plan: a locked route drops learn steps for recipes learned since", function()
    local a = { id = 1, n = "A", y = 290, g = 300, r = { 1, 1 }, known = false, cost = 5 }
    local b = { id = 2, n = "B", y = 290, g = 300, r = { 1, 1 }, known = false }
    local route = plan({ a }, 70, 80, { maxRank = 75, rankCost = 7 })
    local P = load("Core", "Skill", "Plan").Plan
    local saved = P.Freeze(route)
    for _, st in ipairs(saved.steps) do assert(st.kind ~= "learn", "learn steps aren't saved") end
    local thawed = P.Thaw(saved, function(id) return id == 1 and a or b end)
    -- Still unknown: the learn step comes back, cost and all.
    local again = P.Learns(thawed, function() return false end)
    eq(count(again, "learn"), 1); eq(again.steps[1].kind, "learn"); eq(again.total, route.total)
    -- Learned since: gone, and the total no longer pays for it.
    local now = P.Learns(P.Thaw(saved, function() return a end), function(r) return r == a end)
    eq(count(now, "learn"), 0); eq(now.total, route.total - 5); eq(now.unknownCost, nil)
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
        value = function(r) return sale[r.o] and sale[r.o] * 0.95 * r.c end,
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

-- Settings migration -------------------------------------------------------------------

test("settings: old price keys migrate to the shared ones", function()
    local ns = load("Core")
    local function migrate(sellCrafted, reagentSource, migrated)
        local saved = { sellCrafted = sellCrafted, saleSource = "weekMed",
            reagentSource = reagentSource or "listings", migrated = migrated or 4 }
        ns.MigrateSettings(saved)
        eq(saved.sellCrafted, nil); eq(saved.saleSource, nil); eq(saved.reagentSource, nil)
        return saved
    end
    local s = migrate("best")
    eq(s.vendorWhenHigher, true); eq(s.countSales, true); eq(s.sellSource, "weekMed"); eq(s.buySource, "listings")
    s = migrate("ah")
    eq(s.vendorWhenHigher, false); eq(s.countSales, true); eq(s.sellSource, "weekMed")
    s = migrate("vendor")
    eq(s.sellSource, "vendor"); eq(s.countSales, true)
    s = migrate("none")
    eq(s.countSales, false); eq(s.vendorWhenHigher, true); eq(s.sellSource, "weekMed")
    s = migrate("best", "bogus")
    eq(s.buySource, nil, "unknown buy source falls to the default")
    s = migrate("bogus", "weekLow")
    eq(s.buySource, "weekLow"); eq(s.vendorWhenHigher, nil); eq(s.countSales, nil)
    s = migrate("best", "curHigh", 0)
    eq(s.buySource, "listings", "version 1's default moves to listings")
    local fresh = { saleSource = "nonsense" }
    ns.MigrateSettings(fresh)
    eq(fresh.sellSource, nil); eq(fresh.saleSource, nil)
    local new = { buySource = "curMed", countSales = false }
    ns.MigrateSettings(new)
    eq(new.buySource, "curMed"); eq(new.countSales, false)
end)

-- Reagent costs and sale value ----------------------------------------------------------

local function costs(extra)
    local C = load("Cost").Cost
    local bolt = { n = "Bolt", o = 10, c = 1, r = { 11, 4 } }       -- 4 cloth
    local pair = { n = "Pair", o = 20, c = 2, r = { 10, 1 } }       -- 2 from one bolt
    local loop = { n = "Loop", o = 11, c = 1, r = { 10, 1 } }       -- cloth from a bolt
    local buy = extra and extra.buy or { [10] = 100, [11] = 10, [20] = 500 }
    local makes = { [10] = { bolt }, [20] = { pair }, [11] = { loop } }
    return C.New({
        buy = function(id) return buy[id] end,
        recipesFor = function(id) return makes[id] or {} end,
        canCraft = function(r) return not (extra and extra.cannot == r.n) end,
        craft = not (extra and extra.noCraft),
        sell = function(r)
            local sale = extra and extra.sale
            return sale and sale[r.o] and math.floor(sale[r.o] * 0.95), "ah"
        end,
        countSales = not (extra and extra.noSales),
    }), bolt, pair
end

test("cost: crafts a reagent when cheaper, any levels down, divided by yield", function()
    local c, bolt = costs()
    local unit, via = c:Unit(10)
    eq(unit, 40); eq(via, bolt)
    unit, via = c:Unit(20)
    eq(unit, 20, "a bolt (40) makes two"); eq(via and via.n, "Pair")
    eq((c:Unit(11)), 10, "cloth bought: crafting it from a bolt would loop")
end)

test("cost: buys when crafting is dearer, off, or not known", function()
    local c = costs({ buy = { [10] = 30, [11] = 10 } })
    local unit, via = c:Unit(10)
    eq(unit, 30); eq(via, nil)
    c = costs({ noCraft = true })
    eq((c:Unit(10)), 100)
    c = costs({ cannot = "Bolt" })
    eq((c:Unit(10)), 100)
end)

test("cost: value is what ctx.sell gives, times the yield, when sales count", function()
    local c = costs({ sale = { [20] = 100 } })
    local item = { o = 20, c = 2, v = 120 }
    eq(c:Value(item), 190, "2 x floor(100 x 0.95)")
    eq(c:SoldTo(item), "ah")
    eq(c:Value({ c = 1 }), 0, "no item made")
    eq(c:SoldTo({ c = 1 }), nil)
    eq(c:Value({ o = 99, c = 1 }), 0, "no price")
    eq(c:SoldTo({ o = 99, c = 1 }), nil)
    c = costs({ sale = { [20] = 100 }, noSales = true })
    eq(c:Value(item), 0, "sales not counted")
    eq(c:SoldTo(item), nil)
    eq(c:Value(item, true), 190, "Make money counts them anyway")
    eq(c:SoldTo(item, true), "ah")
    c = costs({ sale = { [20] = 100 } })
    eq(c:Value(item, false), 0, "a reagent crafted on the way is not sold")
end)

test("cost: expand to bought items, bags first", function()
    local c = costs()
    local into = {}
    c:Expand(20, 4, into, function(id) return id == 10 and 1 or 0 end, {})
    -- 4 pairs = 2 crafts = 2 bolts; one bolt in bags; the other is 4 cloth.
    eq(into[11], 4); eq(into[10], nil); eq(into[20], nil)
end)

test("plan: sale value lowers the cost and can change the recipe", function()
    local plain = { n = "Plain", y = 50, g = 60, r = { 1, 1 }, known = true }  -- 10, sells for 0
    local resale = { n = "Resale", y = 50, g = 60, r = { 2, 1 }, known = true } -- 30, sells for 25
    local P = load("Core", "Skill", "Plan").Plan
    local route = P.Route({
        recipes = { plain, resale }, from = 1, to = 5, maxRank = 300,
        price = function(id) return ({ 10, 30 })[id] end,
        value = function(r) return r == resale and 25 or 0 end,
        info = function(r) return { known = true, learn = 1 } end,
        rankCost = function() return 0 end,
    })
    eq(crafts(route), "Resale 1-5")
    eq(route.spend, 120); eq(route.sales, 100); eq(route.total, 20)
    eq(route.steps[1].cost, 20)
end)

test("plan: crafts that sell at a profit count as free; fewer crafts win", function()
    local orange = { n = "Orange", y = 50, g = 60, r = { 1, 1 }, known = true }
    local green = { n = "Green", y = 1, g = 20, r = { 1, 1 }, known = true }
    local P = load("Core", "Skill", "Plan").Plan
    local route = P.Route({
        recipes = { orange, green }, from = 10, to = 15, maxRank = 300,
        price = function() return 10 end,
        value = function(r) return r == green and 1000 or 20 end, -- both sell at a profit
        info = function() return { known = true, learn = 1 } end,
        rankCost = function() return 0 end,
    })
    eq(crafts(route), "Orange 10-15")
    eq(route.total, 5 * 10 - 5 * 20, "real net shown")
end)

-- Crafting reagents for skill ---------------------------------------------------------------

-- Shirt (profession 1) takes 2 bolts; Bolt (profession 1) takes 3 cloth. Buying a bolt
-- (25) is cheaper than crafting it (30), but a bolt craft can give a point too.
local function shirtWorld(extra)
    local Cost = load("Core", "Skill", "Cost").Cost
    local bolt = { n = "Bolt", p = 1, o = 10, c = 1, y = 50, g = 60, r = { 11, 3 } }
    local shirt = { n = "Shirt", p = 1, o = 20, c = 1, y = 50, g = 60, r = { 10, 2 } }
    local buy = { [10] = 25, [11] = 10 }
    local c = Cost.New({
        buy = function(id) return buy[id] end,
        recipesFor = function(id) return id == 10 and { bolt } or {} end,
        canCraft = function() return not (extra and extra.unknown) end,
        craft = true, sell = function() return nil end, countSales = false,
    })
    return c, bolt, shirt
end

test("bundle: crafts reagents that give skill when that lowers the cost of a point", function()
    local c, bolt, shirt = shirtWorld()
    -- Buying: 50 a craft for 1 point. Crafting both bolts: 60 for 3 points (orange).
    local spend, points, made = c:Bundle(shirt, 10, 1)
    eq(spend, 60); eq(points, 3); eq(made[bolt], 2)
    eq((c:Unit(10)), 25, "for price alone the bolt is still bought")
end)

test("bundle: grey reagents are bought; unknown ones aren't crafted", function()
    local c, bolt, shirt = shirtWorld()
    bolt.g = 10 -- grey at 10
    local spend, points, made = c:Bundle(shirt, 10, 1)
    eq(spend, 50, "bought"); eq(points, 1); eq(next(made), nil)
    c = shirtWorld({ unknown = true })
    eq(c:Bundle(shirt, 10, 1), nil)
end)

test("plan: a step counts the reagents it crafts towards skill", function()
    local c, bolt, shirt = shirtWorld()
    local P = load("Core", "Skill", "Plan").Plan
    local route = P.Route({
        recipes = { shirt }, from = 10, to = 19, maxRank = 300,
        price = function(id) return (c:Unit(id)) end,
        bundle = function(r, s, chance) return c:Bundle(r, s, chance) end,
        info = function() return { known = true, learn = 1 } end,
        rankCost = function() return 0 end,
    })
    local st = route.steps[1]
    eq(st.crafts, 3, "9 points, 3 per shirt with its bolts")
    eq(st.made[1].recipe, bolt); eq(st.made[1].crafts, 6)
    eq(route.total, 180)
end)

test("plan: a locked route saves recipes as ids and comes back the same", function()
    local c, bolt, shirt = shirtWorld()
    local P = load("Core", "Skill", "Plan").Plan
    local route = P.Route({
        recipes = { shirt }, from = 10, to = 19, maxRank = 300,
        price = function(id) return (c:Unit(id)) end,
        bundle = function(r, s, chance) return c:Bundle(r, s, chance) end,
        info = function() return { known = true, learn = 1 } end,
        rankCost = function() return 0 end,
    })
    shirt.id, bolt.id = 2001, 2002
    local saved = P.Freeze(route)
    eq(saved.steps[1].recipe, shirt.id); eq(saved.steps[1].made[1].recipe, bolt.id)
    local byID = { [shirt.id] = shirt, [bolt.id] = bolt }
    local back = P.Thaw(saved, function(id) return byID[id] end)
    eq(back.steps[1].recipe, shirt); eq(back.steps[1].made[1].recipe, bolt)
    eq(back.steps[1].crafts, 3); eq(back.total, 180)
    eq(P.Thaw(saved, function(id) return id == shirt.id and shirt or nil end), nil, "a recipe gone")
end)

test("knowledge: the Recipes setting decides which unknown recipes routes may use", function()
    UnitGUID = function() return "me" end
    local ns = load("Core", "Skill", "Prices", "Knowledge")
    ns.data = { known = { me = { [1] = true } }, trainer = { [2] = { s = 50, c = 100 } },
        trainerMax = {}, excluded = {} }
    ns.Prices.RecipeItem = function() return 500, "vendor" end
    local known = { id = 1, p = 1, y = 1, g = 10 }
    local trainer = { id = 2, p = 1, y = 50, g = 60 }
    local item = { id = 3, p = 1, y = 50, g = 60, i = 99 }
    local K = ns.Knowledge
    assert(K.Info(known, false, false) and not K.Info(trainer, false, false) and not K.Info(item, false, false), "known")
    assert(K.Info(trainer, true, false) and not K.Info(item, true, false), "trainer")
    assert(not K.Info(trainer, false, true) and K.Info(item, false, true).how == "item", "items, no trainer")
    assert(K.Info(trainer, true, true) and K.Info(item, true, true), "both")
end)

test("money: a step selling a large share of the listings is flagged", function()
    local M = load("Money").Money
    eq(M.Flood(10, 100, 25), nil, "10% of the listings")
    near(M.Flood(62, 100, 25), 0.62)
    eq(M.Flood(5, "none", 25), math.huge, "none listed")
    eq(M.Flood(62, nil, 25), nil, "no data, no warning")
    eq(M.Flood(62, 10, 0), nil, "off")
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
