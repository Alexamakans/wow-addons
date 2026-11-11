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

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
