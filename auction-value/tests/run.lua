-- Offline tests for AuctionValue. Run: luajit tests/run.lua (from auction-value/)
-- The core modules are pure; the real client is only needed for in-game checks.
local failures, passed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

-- Loads the named modules (files under AuctionValue/) into a fresh ns.
local function loadModules(...)
    local ns = {}
    CreateFrame = CreateFrame or function() return { RegisterEvent = function() end, SetScript = function() end } end
    for _, file in ipairs({ ... }) do
        assert(loadfile("AuctionValue/" .. file .. ".lua"))("AuctionValue", ns)
    end
    return ns
end

local DAY = 86400
local NOW = 5 * DAY + 200

test("key: link with and without suffix", function()
    local K = loadModules("Common", "Key").Key
    eq(K.FromLink("|cff1eff00|Hitem:15215::::::588:123:60|h[x]|h|r"), "15215:588")
    eq(K.FromLink("item:2589::::::::"), "2589")
    eq(K.FromLink("not a link"), nil)
    eq(K.Make(15215, 588), "15215:588")
    eq(K.Make(2589, 0), "2589")
end)

test("stats: weighted low/median/p75", function()
    local S = loadModules("Stats").Stats
    local r = S.Summarize({ { unit = 10, qty = 1 }, { unit = 20, qty = 2 }, { unit = 100, qty = 1 } })
    eq(r.l, 10); eq(r.m, 20); eq(r.h, 20); eq(r.q, 4)
    r = S.Summarize({ { unit = 5, qty = 3 } })
    eq(r.l, 5); eq(r.m, 5); eq(r.h, 5); eq(r.q, 3)
    eq(S.Summarize({}), nil)
end)

local function newDB()
    local ns = loadModules("DB")
    return ns.DB.New({})
end

test("db: current says none when the latest scan missed the item", function()
    local db = newDB()
    db:RecordScan("g", { A = { l = 5, m = 6, h = 7, q = 3 } }, 1000)
    eq(db:Current("g", "A").l, 5)
    db:RecordSeen("g", "A", 8, 1, 1500)
    db:RecordScan("g", { B = { l = 1, m = 1, h = 1, q = 1 } }, 2000)
    eq(db:Current("g", "A"), "none")
    eq(db:Current("g", "never"), nil)
    db:RecordSeen("g", "A", 9, 2, 2100)
    local c = db:Current("g", "A")
    eq(c.l, 9); eq(c.q, 2); eq(c.t, 2100); eq(c.m, 6)
end)

test("db: week averages only present days", function()
    local db = newDB()
    local function scan(day, l, m, h)
        db:RecordScan("g", { A = { l = l, m = m, h = h, q = 1 } }, day * DAY + 100)
    end
    scan(-6, 1, 1, 1) -- outside today-6 once now is day 2
    scan(0, 10, 20, 30)
    scan(2, 20, 40, 60)
    local w = db:Week("g", "A", 2 * DAY + 500)
    eq(w.n, 2); eq(w.l, 15); eq(w.m, 30); eq(w.h, 45)
    scan(8, 5, 5, 5)  -- touching the item prunes days older than today-6
    eq(db.data.groups.g.items.A.days[0], nil)
    eq(db:Week("g", "A", 8 * DAY).n, 2)
    eq(db:Week("g", "missing", 8 * DAY), nil)
end)

test("api: price by item id or key, unit cost prefers cheaper vendor", function()
    CreateFrame = CreateFrame or function() return { RegisterEvent = function() end, SetScript = function() end } end
    C_Timer = { After = function(_, f) f() end }
    time = time or os.time
    local ns = loadModules("Common", "Core", "Key", "Stats", "DB", "Price", "API")
    ns.db = ns.DB.New({})
    ns.Group = function() return "g" end
    ns.Now = function() return NOW end
    ns.API.Install()
    ns.db:RecordScan("g", { ["7"] = { l = 10, m = 20, h = 30, q = 5 } }, NOW)
    ns.db:SetVendor(7, 15)
    local A = AuctionValueAPI
    eq(A.Price(7, "curMed"), 20)
    eq(A.Price("7", "curLow"), 10)
    eq(A.Price(7, "curHigh"), 30)
    eq(A.Price(7, "weekHigh"), 30)
    eq(A.Price(7, "bogus"), nil)
    eq(A.UnitCost(7, "curMed"), 15)
    eq(A.VendorBuy(7), 15)
    eq(A.Price(8, "curMed"), nil)
    eq(A.LastScan(), NOW)
    local calls = 0
    A.OnChange(function() calls = calls + 1 end)
    ns.API.Changed()
    eq(calls, 1)
end)

test("api: current keys skip items the scan missed, and follow the open auction house", function()
    CreateFrame = CreateFrame or function() return { RegisterEvent = function() end, SetScript = function() end } end
    C_Timer = { After = function(_, f) f() end }
    time = time or os.time
    local ns = loadModules("Common", "Core", "Key", "Stats", "DB", "Price", "API")
    ns.db = ns.DB.New({})
    ns.Group = function() return "g" end
    ns.MyRealmID = function() return 1 end
    ns.Now = function() return NOW end
    local open = nil
    ns.Scanner = { OpenGroup = function() return open end }
    ns.API.Install()
    ns.db:RecordScan("g", { ["7"] = { l = 1, m = 1, h = 1, q = 1 }, ["9:5"] = { l = 2, m = 2, h = 2, q = 1 } }, NOW - 10)
    ns.db:RecordScan("g", { ["9:5"] = { l = 2, m = 2, h = 2, q = 1 } }, NOW)
    local keys, neutral = AuctionValueAPI.CurrentKeys()
    eq(#keys, 1); eq(keys[1], "9:5"); eq(neutral, false)
    open = ns.NeutralGroup()
    ns.db:RecordScan(open, { ["3"] = { l = 1, m = 1, h = 1, q = 1 } }, NOW)
    keys, neutral = AuctionValueAPI.CurrentKeys()
    eq(#keys, 1); eq(keys[1], "3"); eq(neutral, true)
end)

test("db: item names are kept while the item is, and keys list a group's items", function()
    local ns = loadModules("DB")
    local db = ns.DB.New({})
    db:RecordScan("g", { ["7"] = { l = 1, m = 1, h = 1, q = 1 }, ["9:5"] = { l = 2, m = 2, h = 2, q = 1 } }, NOW)
    db:SetName("7", "Linen Cloth"); db:SetName("9:5", "Sword of the Bear"); db:SetName("8", "Gone")
    eq(db:Name("9:5"), "Sword of the Bear")
    local keys = db:Keys("g")
    table.sort(keys)
    eq(#keys, 2); eq(keys[1], "7"); eq(keys[2], "9:5")
    eq(#db:Keys("other"), 0)
    db:Prune(NOW)
    eq(db:Name("8"), nil); eq(db:Name("7"), "Linen Cloth")
end)

test("search: ranked rows with prices; unknown names fall back to the item ID", function()
    CreateFrame = CreateFrame or function() return { RegisterEvent = function() end, SetScript = function() end } end
    local ns = loadModules("Common", "Key", "Stats", "DB", "Price", "Search")
    local db = ns.DB.New({})
    db:RecordScan("g", { ["1"] = { l = 10, m = 20, h = 30, q = 5 }, ["2"] = { l = 1, m = 2, h = 3, q = 1 },
        ["3"] = { l = 5, m = 5, h = 5, q = 1 } }, NOW)
    local names = { ["1"] = "Wool Cloth", ["2"] = "Linen Cloth" }
    local function nameOf(key) return names[key] end
    local rows = ns.Search.Rows(db, "g", "cloth", nameOf, NOW)
    eq(#rows, 2); eq(rows[1].name, "Linen Cloth"); eq(rows[2].name, "Wool Cloth")
    eq(rows[2].low, 10); eq(rows[2].med, 20); eq(rows[2].week, 20); eq(rows[2].itemID, 1)
    local all = ns.Search.Rows(db, "g", "", nameOf, NOW)
    eq(#all, 3); eq(all[3].name, "item:3"); eq(all[3].unnamed, true)
end)

local function ladderDB()
    local ns = loadModules("DB")
    local db = ns.DB.New({})
    db:RecordLadder("g", "7", { { unit = 5, qty = 2 }, { unit = 3, qty = 4 }, { unit = 5, qty = 1 } }, NOW)
    return db
end

test("db: ladder merges and sorts", function()
    local db = ladderDB()
    eq(db:CostFor("g", "7", 4), 12)
    local cost, avail = db:CostFor("g", "7", 6)
    eq(cost, 22); eq(avail, 7)
end)

test("db: cost beyond listed", function()
    local cost, avail = ladderDB():CostFor("g", "7", 10)
    eq(cost, 27); eq(avail, 7)
end)

test("db: no ladder", function()
    local db = ladderDB()
    eq(db:CostFor("g", "8", 1), nil)
    eq(db:CostFor("other", "7", 1), nil)
end)

test("db: prune drops old ladders, and a ladder alone keeps its item and name", function()
    local db = ladderDB()
    db:SetName("7", "Linen Cloth")
    db:Prune(NOW)
    eq(db:CostFor("g", "7", 1), 3); eq(db:Name("7"), "Linen Cloth")
    db:RecordLadder("g", "7", { { unit = 1, qty = 1 } }, NOW - 8 * DAY)
    db:Prune(NOW)
    eq(db:CostFor("g", "7", 1), nil)
end)

test("db: clear ladders", function()
    local db = ladderDB()
    db:ClearLadders("g")
    eq(db:CostFor("g", "7", 1), nil)
end)

test("lists: duplicate names refused, rename keeps lines", function()
    local L = loadModules("Lists").Lists.New({})
    assert(L:Create("A"))
    local ok, why = L:Create("A"); eq(ok, nil); assert(why)
    eq((L:Create("")), nil)
    L:Add("A", "7", 2)
    assert(L:Create("B"))
    eq((L:Rename("A", "B")), nil)
    assert(L:Rename("A", "C"))
    eq(L:Get("A"), nil)
    eq(#L:Get("C").items, 1)
    eq(L:Get("C").show, true)
    eq(#L:All(), 2)
    L:Delete("B"); eq(#L:All(), 1)
end)

test("lists: duplicate add ignored, want clamps, remove, show", function()
    local data = {}
    local L = loadModules("Lists").Lists.New(data)
    L:Create("A")
    L:Add("A", "7", 2); L:Add("A", "7", 9)
    eq(#L:Get("A").items, 1); eq(L:Get("A").items[1].want, 2)
    L:SetWant("A", "7", 0); eq(L:Get("A").items[1].want, 1)
    L:SetWant("A", "7", 5); eq(L:Get("A").items[1].want, 5)
    L:SetShown("A", false); eq(data.lists[1].show, false)
    L:Remove("A", "7"); eq(#L:Get("A").items, 0)
end)

test("shopping: queue stock is used first, then lists share the rest in order", function()
    local S = loadModules("Shopping").Shopping
    local lists = { { name = "A", show = true, items = { { key = "5", want = 40 } } } }
    local rows = S.ListRows(lists, { ["5"] = 10 }, { [5] = 10 })
    eq(#rows, 1); eq(rows[1].count, 40); eq(rows[1].source, "A"); eq(rows[1].itemID, 5)
    local m = S.Merge({ rows[1], { key = "5", itemID = 5, count = 36, source = "Queue" } }, true)
    eq(#m, 1); eq(m[1].count, 76); eq(#m[1].parts, 2)
    -- own 10 with no queue use: shared in list order
    lists = { { name = "A", show = true, items = { { key = "5", want = 5 } } },
              { name = "B", show = true, items = { { key = "5", want = 20 } } },
              { name = "C", show = false, items = { { key = "5", want = 9 } } } }
    rows = S.ListRows(lists, { ["5"] = 10 }, {})
    eq(#rows, 1); eq(rows[1].source, "B"); eq(rows[1].count, 15)
    -- fromStock never applies to suffixed keys
    lists = { { name = "A", show = true, items = { { key = "5:9", want = 4 } } } }
    eq(S.ListRows(lists, { ["5:9"] = 1 }, { [5] = 1 })[1].count, 3)
end)

test("shopping: merge keeps suffix keys apart, separate mode, cost nil", function()
    local S = loadModules("Shopping").Shopping
    local rows = {
        { key = "123", itemID = 123, count = 2, cost = 100, available = 3, source = "A" },
        { key = "123:45", itemID = 123, count = 1, cost = 50, source = "A" },
        { key = "123", itemID = 123, count = 3, cost = 200, available = 7, source = "B" },
        { key = "9", itemID = 9, count = 1, source = "A" },
        { key = "9", itemID = 9, count = 1, cost = 5, source = "B" },
    }
    local m = S.Merge(rows, true)
    eq(#m, 3)
    eq(m[1].key, "123"); eq(m[1].count, 5); eq(m[1].cost, 300); eq(m[1].available, 7)
    eq(m[2].key, "123:45")
    eq(m[3].key, "9"); eq(m[3].cost, nil); eq(m[3].count, 2)
    local sep = S.Merge(rows, false)
    eq(#sep, 5); eq(#sep[1].parts, 1)
    eq(sep[1].cost, 200); eq(sep[#sep].cost, nil)
end)

test("owned: auction totals split sold (whole sale) from listed (per unit times quantity)", function()
    local ns = loadModules("Owned")
    local ACTIVE, SOLD = 0, 1
    local sold, listed = ns.Owned.AuctionTotals({
        { status = ACTIVE, quantity = 81, buyoutAmount = 143 },
        { status = ACTIVE, quantity = 1, bidAmount = 500 },   -- bid only: its current bid
        { status = ACTIVE, quantity = 2 },                    -- no price at all
        { status = SOLD, quantity = 3, buyoutAmount = 2685 }, -- sold rows show the whole sale
        { status = SOLD, quantity = 1, bidAmount = 700 },
    }, SOLD)
    eq(listed, 81 * 143 + 500)
    eq(sold, 2685 + 700)
end)

print(("%d passed, %d failures"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
