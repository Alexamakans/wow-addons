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
    for _, file in ipairs({ ... }) do
        assert(loadfile("AuctionValue/" .. file .. ".lua"))("AuctionValue", ns)
    end
    return ns
end

local DAY = 86400

test("key: link with and without suffix", function()
    local K = loadModules("Key").Key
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

local function priceDB(prices, vendor)
    local ns = loadModules("DB", "Price")
    local db = ns.DB.New({})
    local byKey = {}
    for key, med in pairs(prices) do byKey[key] = { l = med, m = med, h = med, q = 1 } end
    db:RecordScan("g", byKey, 5 * DAY + 100)
    for id, v in pairs(vendor or {}) do db:SetVendor(id, v) end
    return db, ns.Price
end
local NOW = 5 * DAY + 200

test("price: verdict ah vs vendor", function()
    local db, P = priceDB({ a = 100, b = 40 })
    local kind, diff = P.Verdict(db, "g", "a", 50, NOW)
    eq(kind, "ah"); eq(diff, 45)
    kind, diff = P.Verdict(db, "g", "b", 50, NOW)
    eq(kind, "vendor"); eq(diff, 12)
    eq((P.Verdict(db, "g", "a", 0, NOW)), "ahonly")
    eq((P.Verdict(db, "g", "none", 50, NOW)), nil)
end)

test("price: recipe cost picks cheapest, flags unknown", function()
    local db, P = priceDB({ ["1"] = 30, ["2"] = 20, ["9"] = 200 }, { [3] = 5 })
    local slots = { { itemIDs = { 1, 2 }, qty = 2 }, { itemIDs = { 3 }, qty = 4 } }
    local function have(id) return id == 1 and 1 or 0 end
    local r = P.Recipe(db, "g", slots, { 9, 1, 1 }, have, "weekMed", NOW)
    eq(r.total, 60); eq(r.toBuy, 40); eq(r.value, 190); eq(r.profit, 130); eq(r.complete, true)
    eq(r.rows[1].unit, 20); eq(r.rows[1].have, 1)
    db:SetVendor(3, nil)
    r = P.Recipe(db, "g", slots, { 9, 1, 1 }, have, "weekMed", NOW)
    eq(r.total, nil); eq(r.profit, nil); eq(r.complete, false); eq(r.rows[2].cost, nil)
end)

print(("%d passed, %d failures"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
