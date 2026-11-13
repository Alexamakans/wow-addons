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
    eq(ns.Plan.Value(100, 1, 3), 190)
end)

test("plan: summary per item and in total", function()
    local ns = load("Plan")
    -- 3 crafts yielding 1–3 (2 on average) at 100 per craft, the item selling at 80.
    local s = ns.Plan.Summary(100, 80, 1, 3, 3)
    eq(s.items, 6)
    eq(s.each.cost, 50); eq(s.each.value, 76); eq(s.each.profit, 26)
    eq(s.total.cost, 300); eq(s.total.value, 456); eq(s.total.profit, 156)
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
    eq(ns.Plan.Value(100, nil, nil), 95)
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

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
