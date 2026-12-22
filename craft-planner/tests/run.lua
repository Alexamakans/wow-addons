-- Offline tests for CraftPlanner. Run: lua tests/run.lua (from craft-planner/)
-- The core modules are pure; the real client is only needed for in-game checks.
local failures, passed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

-- Loads the named modules (files under CraftPlanner/) into a fresh ns.
local function load(...)
    local ns = {}
    CreateFrame = CreateFrame or function() return { RegisterEvent = function() end, SetScript = function() end } end
    assert(loadfile("CraftPlanner/Common.lua"))("CraftPlanner", ns)
    for _, file in ipairs({ ... }) do
        assert(loadfile("CraftPlanner/" .. file .. ".lua"))("CraftPlanner", ns)
    end
    return ns
end

local A, B, X = "Player-6951-0000000A", "Player-6951-0000000B", "Player-7000-0000000D"
local G = "6951-Alliance"

test("recipes: For prefers my recipe, else lowest id in group, else nil", function()
    local ns = load("Recipes")
    local data = {}
    local store = ns.Recipes.New(data)
    store:SetChar(A, { name = "Alice", realm = "Realm", group = G })
    store:SetChar(B, { name = "Bob", realm = "Realm", group = G })
    store:SetChar(X, { name = "Xan", realm = "Other", group = "7000-Alliance" })
    store:Record(B, 20, { output = 5, qmin = 1, qmax = 1, slots = {}, skillLine = 1 })
    store:Record(X, 10, { output = 5, qmin = 1, qmax = 1, slots = {}, skillLine = 1 })
    local recipe, mine, crafter = store:For(5, G, A)
    eq(recipe.recipeID, 20); eq(mine, false); eq(crafter, "Bob")
    store:Record(A, 30, { output = 5, qmin = 1, qmax = 1, slots = {}, skillLine = 1 })
    recipe, mine = store:For(5, G, A)
    eq(recipe.recipeID, 30); eq(mine, true)
    eq(store:For(6, G, A), nil)
    store:SetCraft(5, true)
    eq(store:IsCraft(5), true)
    store:SetCraft(5, false)
    eq(data.craft[5], nil)
    -- a reload rebuilds byOutput from the saved tables
    eq(ns.Recipes.New(data):For(5, G, A).recipeID, 30)
end)

test("recipes: Remember stores an unlearned recipe without overwriting or offering it", function()
    local ns = load("Recipes")
    local data = {}
    local store = ns.Recipes.New(data)
    store:SetChar(A, { name = "Alice", realm = "Realm", group = G })
    store:Remember(40, { output = 5, qmin = 1, qmax = 1, slots = { { itemIDs = { 9 }, qty = 2 } }, skillLine = 1 })
    eq(data.recipes[40].slots[1].qty, 2)
    eq(data.known[40], nil)
    eq(store:For(5, G, A), nil) -- nobody knows it: not a way to craft item 5
    store:Record(A, 40, { output = 5, qmin = 1, qmax = 1, slots = { { itemIDs = { 9 }, qty = 3 } }, skillLine = 1 })
    store:Remember(40, { output = 5, qmin = 1, qmax = 1, slots = {}, skillLine = 1 })
    eq(data.recipes[40].slots[1].qty, 3) -- recorded data wins
    eq(store:For(5, G, A).recipeID, 40)
end)

test("recipes: prune a profession, dropped professions, forget a character", function()
    local ns = load("Recipes")
    local data = {}
    local store = ns.Recipes.New(data)
    store:SetChar(A, { name = "Alice", realm = "Realm", group = G })
    store:SetChar(B, { name = "Bob", realm = "Realm", group = G })
    store:Record(A, 10, { output = 5, qmin = 1, qmax = 1, slots = {}, skillLine = 1 })
    store:Record(A, 11, { output = 6, qmin = 1, qmax = 1, slots = {}, skillLine = 1 })
    store:Record(A, 20, { output = 7, qmin = 1, qmax = 1, slots = {}, skillLine = 2 })
    store:Record(B, 11, { output = 6, qmin = 1, qmax = 1, slots = {}, skillLine = 1 })
    -- A full capture of profession 1 that saw only 10: A forgets 11, B still knows it.
    store:Prune(A, 1, { [10] = true })
    eq(store:For(6, G, A).recipeID, 11); eq(select(2, store:For(6, G, A)), false)
    eq(store:For(5, G, A).recipeID, 10); eq(store:For(7, G, A).recipeID, 20)
    -- A dropped profession 2: the first check only remembers, the next drops; recipe 20 is
    -- known by nobody and goes.
    store:SetSkillLines(A, { [1] = true })
    eq(store:For(7, G, A).recipeID, 20)
    store:SetSkillLines(A, { [1] = true, [2] = true })
    store:SetChar(A, { name = "Alice", realm = "Realm", group = G })
    store:SetSkillLines(A, { [1] = true })
    eq(store:For(7, G, A), nil); eq(data.recipes[20], nil)
    -- Forgetting B removes B and recipe 11.
    store:ForgetChar(B)
    eq(store:For(6, G, A), nil); eq(data.chars[B], nil)
    eq(ns.Recipes.New(data):For(5, G, A).recipeID, 10)
end)

-- ctx from plain tables. recipes[item] = { qmin, qmax, slots }; crafting = set of itemIDs.
local function ctxOf(recipes, crafting, prices, bags)
    return {
        recipeFor = function(id) return recipes[id], true end,
        isCraft = function(id) return crafting[id] == true end,
        buy = function(id) return prices[id] end,
        have = function(id) return (bags or {})[id] or 0 end,
        maxDepth = 4,
    }
end

local topSlots = { { itemIDs = { 1 }, qty = 2 }, { itemIDs = { 2 }, qty = 1 } }
local yield2 = { [1] = { qmin = 2, qmax = 2, slots = { { itemIDs = { 3 }, qty = 3 } } } }
local prices = { [1] = 100, [2] = 10, [3] = 20 }

test("plan: buy vs craft cost, fractional yield", function()
    local ns = load("Plan")
    local plan = ns.Plan.Build(ctxOf(yield2, {}, prices), topSlots)
    eq(plan.cost, 210); eq(plan.complete, true)
    plan = ns.Plan.Build(ctxOf(yield2, { [1] = true }, prices), topSlots)
    local row = plan.rows[1]
    eq(row.mode, "craft"); eq(row.unit, 30)
    eq(row.children[1].amount, 3); eq(row.children[1].cost, 60)
    eq(plan.cost, 70)
end)

test("plan: cycles and depth cap price as buy, unknown propagates", function()
    local ns = load("Plan")
    local recipes = {
        [1] = { qmin = 1, qmax = 1, slots = { { itemIDs = { 2 }, qty = 1 } } },
        [2] = { qmin = 1, qmax = 1, slots = { { itemIDs = { 1 }, qty = 1 } } },
    }
    local plan = ns.Plan.Build(ctxOf(recipes, { [1] = true, [2] = true }, { [1] = 7, [2] = 9 }),
        { { itemIDs = { 1 }, qty = 1 } })
    local inner = plan.rows[1].children[1].children[1]
    eq(inner.itemID, 1); eq(inner.mode, "buy"); eq(inner.canCraft, true)
    eq(plan.cost, 7)

    local chain, crafting = {}, {}
    for i = 1, 6 do
        chain[i] = { qmin = 1, qmax = 1, slots = { { itemIDs = { i + 1 }, qty = 1 } } }
        crafting[i] = true
    end
    plan = ns.Plan.Build(ctxOf(chain, crafting, { [7] = 5 }), { { itemIDs = { 1 }, qty = 1 } })
    local depth, node = 0, plan.rows[1]
    while node do
        if node.mode == "craft" then assert(node.depth <= 4, "craft below cap") end
        depth = node.depth
        node = node.children and node.children[1]
    end
    eq(depth, 5)

    plan = ns.Plan.Build(ctxOf({}, {}, { [1] = 100 }), topSlots)
    eq(plan.cost, nil); eq(plan.complete, false)
end)

test("plan: to-buy uses bags first and whole crafts", function()
    local ns = load("Plan")
    local ctx = ctxOf(yield2, { [1] = true }, prices, { [1] = 3 })
    local plan = ns.Plan.Build(ctx, topSlots)
    eq(ns.Plan.ToBuy(ctx, plan, 3), 150)
    eq(ns.Plan.CraftsNeeded(6, 3, 2), 2)
    eq(ns.Plan.CraftsNeeded(4, 9, 1), 1)
    eq(ns.Plan.Value(100, 1, 3), 200)
end)

test("settings: old price keys migrate to the shared ones", function()
    local ns = load("Core")
    local saved = { source = "curLow", outputSource = "weekMed" }
    ns.MigrateSettings(saved)
    eq(saved.buySource, "curLow"); eq(saved.sellSource, "weekMed")
    eq(saved.source, nil); eq(saved.outputSource, nil)
    saved = { source = "junk", outputSource = "vendor" }
    ns.MigrateSettings(saved)
    eq(saved.buySource, nil); eq(saved.sellSource, "vendor")
    saved = { prices = true }
    ns.MigrateSettings(saved)
    eq(saved.buySource, nil); eq(saved.sellSource, nil)
end)

test("plan: summary per item and in total", function()
    local ns = load("Plan")
    -- 3 crafts yielding 1–3 (2 on average) at 100 per craft, the item selling at 80.
    local s = ns.Plan.Summary(100, 80, 1, 3, 3)
    eq(s.items, 6)
    eq(s.each.cost, 50); eq(s.each.value, 80); eq(s.each.profit, 30)
    eq(s.total.cost, 300); eq(s.total.value, 480); eq(s.total.profit, 180)
    -- A missing price leaves value and profit unknown; the cost stays.
    local u = ns.Plan.Summary(100, nil, 1, 1, 2)
    eq(u.each.cost, 100); eq(u.each.value, nil); eq(u.total.profit, nil)
end)

test("plan: bags are shared across branches and levels", function()
    local ns = load("Plan")
    -- A needs 2 C and 1 B; B is crafted from 2 C; 3 C in bags cover A's 2, leaving 1 for B.
    local recipes = { [2] = { qmin = 1, qmax = 1, slots = { { itemIDs = { 3 }, qty = 2 } } } }
    local ctx = ctxOf(recipes, { [2] = true }, { [3] = 10 }, { [3] = 3 })
    local plan = ns.Plan.Build(ctx, { { itemIDs = { 3 }, qty = 2 }, { itemIDs = { 2 }, qty = 1 } })
    eq(ns.Plan.ToBuy(ctx, plan, 1), 10)
    -- The pool resets per call: the same answer twice.
    eq(ns.Plan.ToBuy(ctx, plan, 1), 10)
end)

test("plan: crafts along a sub-row use the to-buy shortfall", function()
    local ns = load("Plan")
    -- A needs 2 B; B is crafted from 3 C (C crafted from D); 2 B in bags: no C crafts needed.
    local recipes = {
        [2] = { qmin = 1, qmax = 1, slots = { { itemIDs = { 3 }, qty = 3 } } },
        [3] = { qmin = 1, qmax = 1, slots = { { itemIDs = { 4 }, qty = 1 } } },
    }
    local ctx = ctxOf(recipes, { [2] = true, [3] = true }, { [4] = 1 }, { [2] = 2 })
    local plan = ns.Plan.Build(ctx, { { itemIDs = { 2 }, qty = 2 } })
    local c = plan.rows[1].children[1]
    eq(c.itemID, 3)
    eq(ns.Plan.CraftsFor(ctx, plan, c, 1), 0)
    eq(ns.Plan.CraftsFor(ctx, plan, plan.rows[1], 1), 0)
    -- A needs 3 B; B yields 1-3; C at 1 per B: 3 B crafts need 3 C.
    recipes = {
        [2] = { qmin = 1, qmax = 3, slots = { { itemIDs = { 3 }, qty = 1 } } },
        [3] = { qmin = 1, qmax = 1, slots = { { itemIDs = { 4 }, qty = 1 } } },
    }
    ctx = ctxOf(recipes, { [2] = true, [3] = true }, { [4] = 1 })
    plan = ns.Plan.Build(ctx, { { itemIDs = { 2 }, qty = 3 } })
    eq(ns.Plan.CraftsFor(ctx, plan, plan.rows[1].children[1], 1), 3)
    eq(ns.Plan.CraftsFor(ctx, plan, plan.rows[1], 1), 3)
    -- A reagent set to buy still has the crafts its shortfall would take: 3 B, 1 in bags.
    ctx = ctxOf(recipes, {}, { [2] = 5 }, { [2] = 1 })
    plan = ns.Plan.Build(ctx, { { itemIDs = { 2 }, qty = 3 } })
    eq(plan.rows[1].mode, "buy")
    eq(ns.Plan.CraftsFor(ctx, plan, plan.rows[1], 1), 2)
    eq(ns.Plan.ToBuy(ctx, plan, 1), 10)
end)

test("plan: qmin guard, ceil epsilon, top output seeds the cycle path", function()
    local ns = load("Plan")
    eq(ns.Plan.CraftsNeeded(3, 0, 0), 3)
    eq(ns.Plan.CraftsNeeded(0.3 * 3 * 10, 0, 1), 9) -- 9.000000000000002 is 9 crafts
    eq(ns.Plan.Value(100, nil, nil), 100)
    local recipes = {
        [1] = { qmin = 1, qmax = 1, slots = { { itemIDs = { 2 }, qty = 1 } } },
        [2] = { qmin = 0, qmax = 0, slots = { { itemIDs = { 1 }, qty = 1 } } },
    }
    local ctx = ctxOf(recipes, { [1] = true, [2] = true }, { [1] = 7, [2] = 9 })
    ctx.output = 1
    local plan = ns.Plan.Build(ctx, { { itemIDs = { 2 }, qty = 1 } })
    local inner = plan.rows[1].children[1]
    eq(inner.itemID, 1); eq(inner.mode, "buy"); eq(inner.children, nil)
    eq(ns.Plan.ToBuy(ctx, plan, 2), 14)
end)

test("extra: reagent and recipe extra, suffix after the count", function()
    local ns = load("Core", "Extra")
    local E = ns.Extra
    local cloth, thread = 2589, 2592
    local stock = { [cloth] = 15, [thread] = 3 }
    local owned = function(id) return stock[id] or 0 end
    eq(E.ReagentExtra(owned, { cloth }), 15)
    local slots = { { itemIDs = { cloth }, qty = 2 }, { itemIDs = { thread }, qty = 1 } }
    eq(E.RecipeExtra(owned, slots, 1), 2)
    eq(E.RecipeExtra(owned, slots, 4), 0)
    eq(E.RecipeExtra(owned, {}, 0), 0)
    local text = E.WithReagentSuffix("2/6 Linen Cloth", 15)
    local count, extra, name = text:find("2/6"), text:find("(+15)", 1, true), text:find("Linen Cloth", 1, true)
    assert(count and extra and name and count < extra and extra < name, text)
    eq(E.WithReagentSuffix("2/6 Linen Cloth", 0), "2/6 Linen Cloth")
end)

test("reagents: plan rows map to slot indexes, sub-rows flatten depth first", function()
    local ns = load("Core", "Plan", "Reagents")
    local R = ns.Reagents
    local schematic = { reagentSlotSchematics = {
        { slotIndex = 1, required = true, quantityRequired = 2, reagents = { { itemID = 1 } } },
        { slotIndex = 2, required = false, quantityRequired = 1, reagents = { { itemID = 9 } } },
        { slotIndex = 3, required = true, quantityRequired = 1, reagents = { { itemID = 2 } } },
    } }
    local plan = ns.Plan.Build(ctxOf(yield2, { [1] = true }, prices), ns.RecipeSlots(schematic))
    local bySlot, rest = R.RowsBySlot(schematic, plan.rows)
    eq(bySlot[1].itemID, 1); eq(bySlot[2], nil); eq(bySlot[3].itemID, 2); eq(#rest, 0)
    local subs = R.Flatten(bySlot[1])
    eq(#subs, 1); eq(subs[1].itemID, 3); eq(subs[1].depth, 2)
    eq(#R.Flatten(bySlot[3]), 0)
    eq(R.Amount(3), "3"); eq(R.Amount(1.5), "1.5")
end)

test("nav: trail push updates the same last recipe, truncate and index", function()
    local N = load("Nav").Nav
    local t = {}
    N.Push(t, { recipeID = 1, crafts = 2, name = "A" })
    N.Push(t, { recipeID = 1, crafts = 5 })
    eq(#t, 1); eq(t[1].crafts, 5); eq(t[1].name, "A")
    N.Push(t, { recipeID = 2, crafts = 3, name = "B" })
    N.Push(t, { recipeID = 3, crafts = 1, name = "C" })
    eq(N.IndexOf(t, 2), 2); eq(N.IndexOf(t, 9), nil)
    N.Truncate(t, 2); eq(#t, 2); eq(t[2].recipeID, 2)
    N.Truncate(t, 0); eq(#t, 0)
end)

test("plan: to-buy list merges items across branches, bags once, sorted, sums to ToBuy", function()
    local ns = load("Plan")
    -- Top needs 2 C and 1 B; B is crafted from 2 C and 1 D; 1 C in bags; D has no price.
    local recipes = { [2] = { qmin = 1, qmax = 1, slots = { { itemIDs = { 3 }, qty = 2 }, { itemIDs = { 4 }, qty = 1 } } } }
    local ctx = ctxOf(recipes, { [2] = true }, { [3] = 10, [5] = 50 }, { [3] = 1 })
    local plan = ns.Plan.Build(ctx, { { itemIDs = { 3 }, qty = 2 }, { itemIDs = { 2 }, qty = 1 }, { itemIDs = { 5 }, qty = 1 } })
    local list = ns.Plan.ToBuyList(ctx, plan, 1)
    eq(#list, 3)
    eq(list[1].itemID, 5); eq(list[1].amount, 1); eq(list[1].cost, 50)
    eq(list[2].itemID, 3); eq(list[2].amount, 3); eq(list[2].cost, 30)
    eq(list[3].itemID, 4); eq(list[3].cost, nil)
    -- With every price known the rows add up to ToBuy.
    ctx = ctxOf(recipes, { [2] = true }, { [3] = 10, [4] = 1, [5] = 50 }, { [3] = 1 })
    plan = ns.Plan.Build(ctx, { { itemIDs = { 3 }, qty = 2 }, { itemIDs = { 2 }, qty = 1 }, { itemIDs = { 5 }, qty = 1 } })
    local sum = 0
    for _, r in ipairs(ns.Plan.ToBuyList(ctx, plan, 2)) do sum = sum + r.cost end
    eq(sum, ns.Plan.ToBuy(ctx, plan, 2))
    -- Everything in bags: empty list.
    ctx = ctxOf(recipes, {}, { [3] = 10, [2] = 5, [5] = 50 }, { [3] = 9, [2] = 9, [5] = 9 })
    plan = ns.Plan.Build(ctx, { { itemIDs = { 3 }, qty = 2 }, { itemIDs = { 2 }, qty = 1 }, { itemIDs = { 5 }, qty = 1 } })
    eq(#ns.Plan.ToBuyList(ctx, plan, 1), 0)
end)

test("plan: to-buy list uses costFor", function()
    local ns = load("Plan")
    local ctx = ctxOf({}, {}, { [5] = 50 }, {})
    ctx.costFor = function(id, n) return 7 end
    local plan = ns.Plan.Build(ctx, { { itemIDs = { 5 }, qty = 2 } })
    local list = ns.Plan.ToBuyList(ctx, plan, 1)
    eq(#list, 1); eq(list[1].cost, 7)
    eq(ns.Plan.ToBuy(ctx, plan, 1), 7)
    ctx.costFor = function() return nil end -- no ladder: unit x amount
    eq(ns.Plan.ToBuyList(ctx, plan, 1)[1].cost, 100)
    eq(ns.Plan.ToBuy(ctx, plan, 1), 100)
end)

test("recipes: fold state is per item and saved", function()
    local ns = load("Recipes")
    local data = {}
    local store = ns.Recipes.New(data)
    eq(store:IsOpen(5), false)
    store:SetOpen(5, true); eq(store:IsOpen(5), true)
    eq(ns.Recipes.New(data):IsOpen(5), true)
    store:SetOpen(5, false); eq(data.open[5], nil)
end)

test("tree: folded summary, open children, indent cap, rest rows, fold state", function()
    local ns = load("Plan", "Tree")
    -- Top: slot 1 = A (craft) <- B (craft) <- C (craft) <- D (buy); slot 2 = E (buy).
    local recipes = {
        [1] = { qmin = 1, qmax = 1, slots = { { itemIDs = { 2 }, qty = 1 } } },
        [2] = { qmin = 1, qmax = 1, slots = { { itemIDs = { 3 }, qty = 1 } } },
        [3] = { qmin = 1, qmax = 1, slots = { { itemIDs = { 4 }, qty = 1 } } },
    }
    local ctx = ctxOf(recipes, { [1] = true, [2] = true, [3] = true }, { [4] = 7, [5] = 1 })
    local plan = ns.Plan.Build(ctx, { { itemIDs = { 1 }, qty = 1 }, { itemIDs = { 5 }, qty = 1 } })
    local slots = { { slot = "s1", node = plan.rows[1] }, { slot = "s2", node = plan.rows[2] } }
    local open = {}
    local isOpen = function(id) return open[id] == true end
    -- All folded: slot, summary, slot.
    local e = ns.Tree.Entries(slots, {}, isOpen)
    eq(#e, 3)
    eq(e[1].kind, "slot"); eq(e[1].arrow, "closed")
    eq(e[2].kind, "summary"); eq(e[2].count, 1); eq(e[2].level, 1); eq(e[2].node, plan.rows[1])
    eq(e[3].kind, "slot"); eq(e[3].arrow, nil)
    eq(ns.Tree.FoldState(plan, isOpen), "unfold")
    -- A open, B closed: B's row carries the arrow, no summary under it.
    open[1] = true
    e = ns.Tree.Entries(slots, {}, isOpen)
    eq(#e, 3); eq(e[2].kind, "row"); eq(e[2].node.itemID, 2); eq(e[2].arrow, "closed"); eq(e[2].level, 1)
    -- Everything open: D is depth 4 -> level 2, one extra marker.
    open[2], open[3] = true, true
    e = ns.Tree.Entries(slots, {}, isOpen)
    eq(#e, 5)
    eq(e[3].node.itemID, 3); eq(e[3].level, 2); eq(e[3].extra, 0)
    eq(e[4].node.itemID, 4); eq(e[4].level, 2); eq(e[4].extra, 1); eq(e[4].arrow, nil)
    eq(ns.Tree.FoldState(plan, isOpen), "fold")
    local crafted = ns.Tree.Crafted(plan)
    eq(#crafted, 3); eq(crafted[1], 1); eq(crafted[3], 3)
    -- A node with no slot comes after the slots as a row.
    e = ns.Tree.Entries({}, { plan.rows[2] }, isOpen)
    eq(#e, 1); eq(e[1].kind, "row"); eq(e[1].level, 0)
    -- Nothing crafted: no fold state.
    plan = ns.Plan.Build(ctxOf({}, {}, { [5] = 1 }), { { itemIDs = { 5 }, qty = 1 } })
    eq(ns.Tree.FoldState(plan, isOpen), nil)
end)


test("recipes: For returns the crafter guid", function()
    local ns = load("Recipes")
    local store = ns.Recipes.New({})
    store:SetChar(A, { name = "Alice", realm = "Realm", group = G })
    store:SetChar(B, { name = "Bob", realm = "Realm", group = G })
    store:Record(B, 20, { output = 5, qmin = 1, qmax = 1, slots = {}, skillLine = 1 })
    local _, mine, name, guid = store:For(5, G, A)
    eq(mine, false); eq(name, "Bob"); eq(guid, B)
    store:Record(A, 30, { output = 5, qmin = 1, qmax = 1, slots = {}, skillLine = 1 })
    _, mine, _, guid = store:For(5, G, A)
    eq(mine, true); eq(guid, A)
end)

test("queue: add accumulates, crafted counts down and removes", function()
    local ns = load("Queue")
    local data = {}
    local q = ns.Queue.New(data)
    q:Add(A, 10, 10, 1); q:Add(A, 10, 5, 2)
    eq(q:Entries(A)[1].remaining, 15)
    eq(data.queues[A].created, 1)
    q:Crafted(A, 10, 15)
    eq(#q:Entries(A), 0); eq(data.queues[A], nil)
end)

test("queue: All is oldest first", function()
    local ns = load("Queue")
    local q = ns.Queue.New({})
    q:Add(A, 10, 1, 2); q:Add(B, 10, 1, 1)
    local all = q:All()
    eq(all[1].owner, B); eq(all[2].owner, A)
end)

test("queue: All keeps only queues of characters in the group", function()
    local ns = load("Queue")
    local q = ns.Queue.New({})
    q:Add(A, 10, 1, 1); q:Add(X, 10, 1, 2); q:Add("Player-6951-0000000E", 10, 1, 3) -- E: unknown
    local chars = { [A] = { group = G }, [X] = { group = "7000-Alliance" } }
    local all = q:All(G, chars)
    eq(#all, 1); eq(all[1].owner, A)
    eq(#q:All(), 3)
end)

test("queue: usable defaults on", function()
    local ns = load("Queue")
    local data = {}
    local q = ns.Queue.New(data)
    eq(q:IsUsable(A), true)
    q:SetUsable(A, false)
    eq(data.optOut[A], true); eq(q:IsUsable(A), false)
    q:ForgetChar(A)
    eq(data.optOut[A], nil)
end)

test("queue: per-character override beats the account value", function()
    local ns = load("Queue")
    local data = {}
    local q = ns.Queue.New(data)
    q:SetOverride(X, A, false)
    eq(q:IsUsable(A, X), false); eq(q:IsUsable(A), true); eq(q:Override(X, A), false)
    q:SetUsable(A, false)
    q:SetOverride(X, A, true)
    eq(q:IsUsable(A, X), true); eq(q:IsUsable(A), false)
    q:SetOverride(X, A, nil)
    eq(q:IsUsable(A, X), false); eq(q:Override(X, A), nil); eq(data.overrides[X], nil)
end)

test("queue: ForgetChar clears overrides both ways", function()
    local ns = load("Queue")
    local data = {}
    local q = ns.Queue.New(data)
    q:SetOverride(A, X, false); q:SetOverride(X, A, true)
    q:ForgetChar(A)
    eq(data.overrides[A], nil); eq(q:Override(X, A), nil); eq(data.overrides[X], nil)
end)

-- Needs fixture: recipe 1 = gloves (900) from 2 leather (10, craftable by recipe 2) and 1
-- elixir (20); recipe 2 = leather from 3 of item 30. Leather is set to craft.
-- opts: queues = { {owner, created, entries} }, stock[guid][item] = {bags, mail, bank},
-- usable[guid] = false, crafter[item] = guid (else the owner), costFor.
local C = "Player-6951-0000000C"
local function needsFor(opts)
    local ns = load("Plan", "Needs")
    local recipes = {
        [1] = { recipeID = 1, output = 900, qmin = 1, qmax = 1, slots = { { itemIDs = { 10 }, qty = 2 }, { itemIDs = { 20 }, qty = 1 } } },
        [2] = { recipeID = 2, output = 10, qmin = 1, qmax = 1, slots = { { itemIDs = { 30 }, qty = 3 } } },
        [3] = { recipeID = 3, output = 950, qmin = 1, qmax = 1, slots = { { itemIDs = { 30 }, qty = 1 } } },
    }
    local byOutput = { [900] = recipes[1], [10] = recipes[2], [950] = recipes[3] }
    local stock = opts.stock or {}
    return ns.Needs.Compute({
        queues = opts.queues or { { owner = A, created = 1, entries = { { recipeID = 1, remaining = 5 } } } },
        recipe = function(id) return recipes[id] end,
        ctxFor = function(owner)
            return {
                recipeFor = function(id)
                    local r = byOutput[id]
                    if not r then return nil end
                    local g = (opts.crafter or {})[id] or owner
                    return r, g == owner, "Some One", g
                end,
                isCraft = function(id) return id == 10 end,
                buy = function() return 10 end,
                have = function() return 0 end,
            }
        end,
        holdings = function(item)
            local list = {}
            for guid, items in pairs(stock) do
                local s = items[item]
                if s then list[#list + 1] = { guid = guid, name = guid, bags = s.bags or 0, bank = s.bank or 0, mail = s.mail or 0 } end
            end
            return list
        end,
        usable = function(guid) return (opts.usable or {})[guid] ~= false end,
        unit = opts.unit or function() return 10 end,
        costFor = opts.costFor,
        nameOf = function(guid) return guid end,
    })
end

local function find(list, pred)
    for _, row in ipairs(list) do
        local ok = true
        for k, v in pairs(pred) do if row[k] ~= v then ok = false end end
        if ok then return row end
    end
end

local function count(list, itemID)
    local n = 0
    for _, row in ipairs(list) do if row.itemID == itemID then n = n + row.count end end
    return n
end

test("needs: buys what nobody holds", function()
    local a = needsFor({}).byChar[A]
    eq(#a.entries, 1); eq(a.entries[1].output, 900); eq(a.entries[1].remaining, 5)
    local craft = find(a.crafts, { itemID = 10 })
    eq(craft.crafts, 10); eq(craft.recipeID, 2); eq(craft.forGuid, A)
    eq(count(a.buys, 30), 30); eq(count(a.buys, 20), 5); eq(#a.buys, 2)
    eq(a.items[30].need, 30); eq(a.items[30].have, 0); eq(a.items[10].need, 10)
    eq(#a.requests, 0); eq(#a.collect, 0)
end)

test("needs: own bags, then mail/bank as collect", function()
    local a = needsFor({ stock = { [A] = { [30] = { bags = 10, mail = 5, bank = 5 } } } }).byChar[A]
    eq(find(a.collect, { itemID = 30, where = "mail" }).count, 5)
    eq(find(a.collect, { itemID = 30, where = "bank" }).count, 5)
    eq(count(a.buys, 30), 10); eq(a.fromBags[30], 10)
    eq(a.items[30].have, 10); eq(a.items[30].need, 30)
end)

test("needs: fromStock is what the queue takes from the character's own stock", function()
    local a = needsFor({ stock = { [A] = { [30] = { bags = 10, mail = 5, bank = 5 } } } }).byChar[A]
    eq(a.fromStock[30], 20)
    eq(needsFor({}).byChar[A].fromStock[30], nil)
end)

test("needs: fromStock also counts stock sent to another character's queue", function()
    local r = needsFor({ stock = { [B] = { [30] = { bags = 4 } }, [C] = { [30] = { bank = 20 } } } })
    eq(r.byChar[C].fromStock[30], 20); eq(r.byChar[B].fromStock[30], 4)
end)

test("needs: Requests lists own use as keep and sends with what they take from stock", function()
    local ns = load("Plan", "Needs")
    local r = needsFor({ stock = { [A] = { [30] = { bags = 10, bank = 5 } }, [B] = { [30] = { bags = 4 } } } })
    local req = ns.Needs.Requests(r, function(g) return "Name " .. g end)
    eq(req.keep[A][30].count, 15); eq(req.keep[A][30].reason, "queued for crafting")
    local s = find(req.sends, { from = B, itemID = 30 })
    eq(s.to, A); eq(s.toName, "Name " .. A); eq(s.count, 4); eq(s.claim, 4); eq(s.reason, "for crafting")
    eq(req.keep[B], nil)
end)

test("needs: alts largest first, bags before bank", function()
    local r = needsFor({ stock = { [B] = { [30] = { bags = 4 } }, [C] = { [30] = { bank = 20 } } } })
    local a = r.byChar[A]
    eq(#a.requests, 2)
    eq(a.requests[1].from, C); eq(a.requests[1].count, 20); eq(a.requests[1].bank, 20); eq(a.requests[1].bags, 0)
    eq(a.requests[2].from, B); eq(a.requests[2].count, 4); eq(a.requests[2].bags, 4)
    eq(count(a.buys, 30), 6)
    local send = r.byChar[C].sends[1]
    eq(send.itemID, 30); eq(send.count, 20); eq(send.to, A); eq(send.bank, 20)
    eq(r.byChar[B].sends[1].count, 4)
end)

test("needs: opted-out owner", function()
    local a = needsFor({ usable = { [A] = false }, stock = { [A] = { [30] = { bags = 30 } } } }).byChar[A]
    eq(count(a.buys, 30), 30); eq(a.fromBags[30], nil); eq(#a.requests, 0)
end)

test("needs: two queues share one pool, an owner's own queue keeps its stock", function()
    local r = needsFor({
        queues = {
            { owner = A, created = 1, entries = { { recipeID = 1, remaining = 5 } } },
            { owner = B, created = 2, entries = { { recipeID = 2, remaining = 10 } } },
        },
        stock = { [B] = { [30] = { bags = 30 } } },
    })
    local a, b = r.byChar[A], r.byChar[B]
    eq(#a.requests, 0); eq(count(a.buys, 30), 30)
    eq(b.fromBags[30], 30); eq(count(b.buys, 30), 0); eq(#b.sends, 0)
    eq(find(b.crafts, { itemID = 10 }), nil) -- recipe 2's own output is the entry, not a sub-craft
end)

test("needs: surplus beyond the other queue is requestable", function()
    local r = needsFor({
        queues = {
            { owner = A, created = 1, entries = { { recipeID = 1, remaining = 5 } } },
            { owner = B, created = 2, entries = { { recipeID = 2, remaining = 10 } } },
        },
        stock = { [B] = { [30] = { bags = 45 } } },
    })
    local a, b = r.byChar[A], r.byChar[B]
    eq(#a.requests, 1); eq(a.requests[1].from, B); eq(a.requests[1].count, 15); eq(a.requests[1].bags, 15)
    eq(count(a.buys, 30), 15)
    eq(b.fromBags[30], 30); eq(count(b.buys, 30), 0)
end)

test("needs: a finished queue releases what it reserved but didn't use", function()
    -- A reserves its 30 of item 30 in pass 1, but C's leather means A crafts none, so B gets them.
    local r = needsFor({
        queues = {
            { owner = A, created = 1, entries = { { recipeID = 1, remaining = 5 } } },
            { owner = B, created = 2, entries = { { recipeID = 3, remaining = 30 } } },
        },
        stock = { [A] = { [30] = { bags = 30 } }, [C] = { [10] = { bags = 10 } } },
    })
    local b = r.byChar[B]
    eq(#b.requests, 1); eq(b.requests[1].from, A); eq(b.requests[1].count, 30); eq(b.requests[1].bags, 30)
    eq(count(b.buys, 30), 0)
end)

test("needs: a newer queue's stock it won't use is offered to an older queue", function()
    -- Alone, B would craft its leather from its own 30 of item 30; with C's leather it needs
    -- none of them, so A (older) gets them instead of buying.
    local r = needsFor({
        queues = {
            { owner = A, created = 1, entries = { { recipeID = 3, remaining = 30 } } },
            { owner = B, created = 2, entries = { { recipeID = 1, remaining = 5 } } },
        },
        stock = { [B] = { [30] = { bags = 30 } }, [C] = { [10] = { bags = 10 } } },
    })
    local a, b = r.byChar[A], r.byChar[B]
    eq(count(a.buys, 30), 0)
    local req = find(a.requests, { itemID = 30 })
    eq(req.from, B); eq(req.count, 30); eq(req.bags, 30)
    eq(find(b.requests, { itemID = 10 }).from, C); eq(b.fromBags[30], nil)
end)

test("needs: alt-only intermediate, the alt's reagents planned on the alt", function()
    local r = needsFor({ crafter = { [10] = B }, stock = { [B] = { [10] = { bags = 4 }, [30] = { bags = 5 } },
        [C] = { [30] = { bank = 20 } } } })
    local a, b = r.byChar[A], r.byChar[B]
    eq(#a.requests, 1)
    local req = a.requests[1]
    eq(req.from, B); eq(req.itemID, 10); eq(req.count, 10); eq(req.bags, 4); eq(req.crafted, true)
    local craft = find(b.crafts, { itemID = 10 })
    eq(craft.crafts, 6); eq(craft.forGuid, A); eq(craft.recipeID, 2)
    eq(#a.crafts, 0)
    eq(count(a.buys, 30), 0); eq(a.items[30], nil)
    eq(find(b.sends, { to = A }).count, 10); eq(find(b.sends, { to = A }).crafted, true)
    -- B's 6 crafts take 18 of item 30: 5 from its bags, 13 from C's bank.
    eq(b.items[30].need, 18); eq(b.fromBags[30], 5)
    local req = find(b.requests, { itemID = 30 })
    eq(req.from, C); eq(req.count, 13); eq(req.bank, 13)
    eq(count(b.buys, 30), 0)
end)

test("needs: cost uses costFor when given", function()
    local a = needsFor({ costFor = function(id, n) if id == 20 and n == 5 then return 999, 5 end end }).byChar[A]
    local buy = find(a.buys, { itemID = 20 })
    eq(buy.cost, 999); eq(buy.available, 5)
    eq(find(a.buys, { itemID = 30 }).cost, 300) -- no ladder: unit × count
    eq(a.buys[1].itemID, 20) -- highest cost first
end)

test("plan: to-buy list prices what the ladder lacks at the unit price", function()
    local ns = load("Plan")
    local ctx = ctxOf({}, {}, { [5] = 10 }, {})
    ctx.costFor = function() return 20, 2 end
    local plan = ns.Plan.Build(ctx, { { itemIDs = { 5 }, qty = 5 } })
    local row = ns.Plan.ToBuyList(ctx, plan, 1)[1]
    eq(row.cost, 50); eq(row.available, 2)
    ctx = ctxOf({}, {}, {}, {})
    ctx.costFor = function() return 20, 2 end
    plan = ns.Plan.Build(ctx, { { itemIDs = { 5 }, qty = 5 } })
    eq(ns.Plan.ToBuyList(ctx, plan, 1)[1].cost, nil)
    eq(ns.Plan.ToBuy(ctx, plan, 1), nil)
end)

test("needs: a short ladder is topped up at the unit price", function()
    local a = needsFor({ costFor = function(id, n) if id == 20 then return 20, 2 end end }).byChar[A]
    local buy = find(a.buys, { itemID = 20 })
    eq(buy.available, 2); eq(buy.cost, 20 + (buy.count - 2) * 10)
    local b = needsFor({ costFor = function(id, n) if id == 30 then return 20, 2 end end, unit = function() return nil end }).byChar[A]
    eq(find(b.buys, { itemID = 30 }).cost, nil)
end)

test("needs: unknown recipe is skipped", function()
    local a = needsFor({ queues = { { owner = A, created = 1, entries = { { recipeID = 404, remaining = 3 } } } } }).byChar[A]
    eq(#a.crafts, 0); eq(#a.buys, 0); eq(#a.entries, 1); eq(a.entries[1].output, nil)
end)

test("needs: other characters' buys, without soulbound ones", function()
    local ns = load("Plan", "Needs")
    local result = needsFor({ queues = {
        { owner = A, created = 1, entries = { { recipeID = 1, remaining = 5 } } },
        { owner = C, created = 2, entries = { { recipeID = 3, remaining = 2 } } },
    } })
    -- Item 20 binds when picked up; item 30 doesn't bind.
    local bound = { [20] = true, [30] = false }
    local rows = ns.Needs.OthersBuys(result, B, function(id) return bound[id] end)
    eq(#rows, 2)
    eq(rows[1].itemID, 30); eq(rows[1].count, 30); eq(rows[1].forGuid, A)
    eq(rows[2].itemID, 30); eq(rows[2].count, 2); eq(rows[2].forGuid, C)
    eq(#ns.Needs.OthersBuys(result, A, function(id) return bound[id] end), 1, "not my own")
    eq(#ns.Needs.OthersBuys(result, B, function() return nil end), 0, "unknown bind type is left out")
end)

test("needs: the shopping list merges my buys with others' per item", function()
    local ns = load("Plan", "Needs")
    local result = needsFor({ queues = {
        { owner = A, created = 1, entries = { { recipeID = 1, remaining = 5 } } },
        { owner = C, created = 2, entries = { { recipeID = 3, remaining = 2 } } },
    } })
    local bound = { [20] = true, [30] = false }
    local function soulbound(id) return bound[id] end
    local list = ns.Needs.ShoppingList(result, A, soulbound)
    eq(#list, 2)
    eq(list[1].itemID, 30); eq(list[1].count, 32); eq(list[1].cost, 320) -- highest cost first
    eq(#list[1].others, 1); eq(list[1].others[1].guid, C); eq(list[1].others[1].count, 2)
    eq(list[2].itemID, 20); eq(list[2].count, 5); eq(#list[2].others, 0, "my own, bound or not")
    list = ns.Needs.ShoppingList(result, B, soulbound)
    eq(#list, 1, "others' soulbound item left out"); eq(list[1].count, 32); eq(#list[1].others, 2)
    result = needsFor({ unit = function() return nil end })
    eq(ns.Needs.ShoppingList(result, B, soulbound)[1].cost, nil, "unpriced")
end)

test("plan: a listings buy price is for the amount needed", function()
    local ns = load("Plan")
    -- 2 listed at 10 each (cost 20), the rest at 100 (Now high): needing 4 costs more than 10 each.
    AuctionValueAPI = {
        CostFor = function(_, n) return math.min(n, 2) * 10, 2 end,
        Price = function() return 100 end,
    }
    local ctx = ctxOf({}, {}, {})
    ctx.buy = function(id, n) return ns.Price.Buy(id, "listings", n) end
    local plan = ns.Plan.Build(ctx, { { itemIDs = { 5 }, qty = 4 } })
    AuctionValueAPI = nil
    eq(plan.rows[1].unit, (20 + 2 * 100) / 4)
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
