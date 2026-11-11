-- Offline tests for MailStash. Run: luajit tests/run.lua (from mail-stash/)
-- Rules and Plan are pure; Run is driven through a fake game api.
local failures, passed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

-- Loads the named modules (files under MailStash/) into a fresh ns.
local function load(...)
    local ns = {}
    CreateFrame = CreateFrame or function() return { RegisterEvent = function() end, SetScript = function() end } end
    assert(loadfile("MailStash/Common.lua"))("MailStash", ns)
    for _, file in ipairs({ ... }) do
        assert(loadfile("MailStash/" .. file .. ".lua"))("MailStash", ns)
    end
    return ns
end

local function settings(over)
    local s = { destination = "Bank Alt", keepPotions = true, keepElixirs = true, keepFlasks = true, keepFood = true,
        keepBandages = true, keepReagents = true, keepAmmo = true, keepTools = true }
    for k, v in pairs(over or {}) do s[k] = v end
    return s
end
local function lists(over)
    local l = { keep = {}, send = {}, routes = {} }
    for k, v in pairs(over or {}) do l[k] = v end
    return l
end
local function isSelf(n) return n == "Me Self" end
local HERB = { id = 765, classID = 7, subClassID = 9 }
local POTION = { id = 118, classID = 0, subClassID = 1 }
local PICK = { id = 2901, classID = 7, subClassID = 11 }

-- Rules ------------------------------------------------------------------------

test("rules: plain item goes to the default destination", function()
    local R = load("Rules").Rules
    local a, d = R.Decide(HERB, lists(), settings(), isSelf)
    eq(a, "send"); eq(d, "Bank Alt")
end)

test("rules: default categories keep", function()
    local R = load("Rules").Rules
    local function check(item, reason)
        local a, d = R.Decide(item, lists(), settings(), isSelf)
        eq(a, "keep", reason); eq(d, reason)
    end
    check(POTION, "potion")
    check(PICK, "tool")
    check({ id = 1, classID = 6, subClassID = 2 }, "ammo")
    check({ id = 2, classID = 5, subClassID = 0 }, "reagent")
    check({ id = 17020, classID = 15, subClassID = 1 }, "reagent") -- Arcane Powder on Forever
    check({ id = 6256, classID = 2, subClassID = 20 }, "tool")
    local a, d = R.Decide(POTION, lists(), settings({ keepPotions = false }), isSelf)
    eq(a, "send"); eq(d, "Bank Alt")
end)

test("rules: keep list beats everything", function()
    local R = load("Rules").Rules
    local a, d = R.Decide(HERB, lists({ keep = { [765] = true }, routes = { { item = 765, to = "X" } } }), settings(), isSelf)
    eq(a, "keep"); eq(d, "keep list")
end)

test("rules: always-send beats a default category", function()
    local R = load("Rules").Rules
    local a, d = R.Decide(POTION, lists({ send = { [118] = true } }), settings(), isSelf)
    eq(a, "send"); eq(d, "Bank Alt")
end)

test("rules: a route beats a default category", function()
    local R = load("Rules").Rules
    local a, d = R.Decide(POTION, lists({ routes = { { class = 0, subclass = 1, to = "Pot Alt" } } }), settings(), isSelf)
    eq(a, "send"); eq(d, "Pot Alt")
end)

test("rules: item route beats category route", function()
    local R = load("Rules").Rules
    local a, d = R.Decide(HERB, lists({ routes = { { class = 7, to = "A" }, { item = 765, to = "B" } } }), settings(), isSelf)
    eq(a, "send"); eq(d, "B")
    a, d = R.Decide(HERB, lists({ routes = { { class = 7, subclass = 9, to = "C" }, { class = 7, to = "A" } } }), settings(), isSelf)
    eq(a, "send"); eq(d, "C")
    a, d = R.Decide(HERB, lists({ routes = { { class = 7, subclass = 5, to = "C" }, { class = 7, to = "A" } } }), settings(), isSelf)
    eq(a, "send"); eq(d, "A")
end)

test("rules: route to self keeps, even always-send", function()
    local R = load("Rules").Rules
    local a, d = R.Decide(HERB, lists({ send = { [765] = true }, routes = { { item = 765, to = "Me Self" } } }), settings(), isSelf)
    eq(a, "keep"); eq(d, "route to self")
end)

-- Plan -------------------------------------------------------------------------

local slot = 0
local function stack(id, count, classID, subClassID)
    slot = slot + 1
    return { bag = 0, slot = slot, id = id, count = count, classID = classID or 7, subClassID = subClassID or 9,
        name = "Item " .. id, icon = 1 }
end

test("plan: 30 stacks across two destinations → 12/12/6 for A, then B", function()
    local P = load("Rules", "Plan").Plan
    local stacks = {}
    for i = 1, 26 do stacks[#stacks + 1] = stack(765, 20) end
    for i = 1, 4 do stacks[#stacks + 1] = stack(2589, 20, 7, 5) end
    local plan = P.Build(stacks, lists({ routes = { { class = 7, subclass = 5, to = "Cloth Alt" } } }), settings(), isSelf)
    eq(#plan.batches, 4); eq(plan.mailCount, 4); eq(plan.stackCount, 30)
    local want = { { "Bank Alt", 1, 3, 12 }, { "Bank Alt", 2, 3, 12 }, { "Bank Alt", 3, 3, 2 }, { "Cloth Alt", 1, 1, 4 } }
    for i, w in ipairs(want) do
        local b = plan.batches[i]
        eq(b.dest, w[1]); eq(b.index, w[2]); eq(b.total, w[3]); eq(#b.stacks, w[4], "batch " .. i)
    end
    eq(plan.dests[1].name, "Bank Alt"); eq(plan.dests[2].name, "Cloth Alt")
end)

test("plan: lines sum stacks per item; kept items listed with reason", function()
    local P = load("Rules", "Plan").Plan
    local plan = P.Build({ stack(765, 20), stack(765, 14), stack(118, 5, 0, 1) }, lists(), settings(), isSelf)
    eq(#plan.dests[1].lines, 1); eq(plan.dests[1].lines[1].count, 34); eq(#plan.dests[1].lines[1].stacks, 2)
    eq(#plan.kept, 1); eq(plan.kept[1].id, 118); eq(plan.kept[1].reason, "potion"); eq(plan.kept[1].count, 5)
end)

test("plan: skipped items stay out after a rebuild", function()
    local P = load("Rules", "Plan").Plan
    local stacks = { stack(765, 20), stack(2589, 20, 7, 5) }
    for _ = 1, 2 do
        local plan = P.Build(stacks, lists(), settings(), isSelf, { [765] = true })
        eq(plan.stackCount, 1); eq(plan.batches[1].stacks[1].id, 2589)
        eq(#plan.skippedLines, 1); eq(plan.skippedLines[1].id, 765); eq(plan.skippedLines[1].dest, "Bank Alt")
    end
end)

test("plan: unmailable items are dropped", function()
    local P = load("Rules", "Plan").Plan
    local plan = P.Build({ stack(765, 20) }, lists(), settings(), isSelf, nil, { [765] = true })
    eq(plan.stackCount, 0); eq(#plan.dests, 0); eq(#plan.kept, 0); eq(#plan.skippedLines, 0)
end)

test("plan: no destination / self destination sends nothing", function()
    local P = load("Rules", "Plan").Plan
    local stacks = { stack(765, 20), stack(2589, 20, 7, 5) }
    local l = lists({ routes = { { class = 7, subclass = 5, to = "Cloth Alt" } } })
    local plan = P.Build(stacks, l, settings({ destination = "" }), isSelf)
    eq(P.Blocked(settings({ destination = "" }), isSelf), "no destination")
    eq(plan.stackCount, 1); eq(plan.batches[1].dest, "Cloth Alt")
    plan = P.Build(stacks, l, settings({ destination = "Me Self" }), isSelf)
    eq(P.Blocked(settings({ destination = "Me Self" }), isSelf), "self")
    eq(plan.stackCount, 1)
    eq(P.Blocked(settings(), isSelf), nil)
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
