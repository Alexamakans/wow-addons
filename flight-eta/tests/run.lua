-- Offline tests for FlightETA. Run: luajit tests/run.lua (from flight-eta/)
-- Timings and Tracker are pure; the flight glue needs the real client.
local failures, passed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end
local function near(a, b, tol, msg)
    if type(a) ~= "number" or math.abs(a - b) > tol then
        error((msg or "") .. " expected " .. b .. " ±" .. tol .. ", got " .. tostring(a), 2)
    end
end

-- Loads the named modules (files under FlightETA/) into a fresh ns.
local function load(...)
    local ns = {}
    CreateFrame = CreateFrame or function() return { RegisterEvent = function() end, SetScript = function() end } end
    assert(loadfile("FlightETA/Common.lua"))("FlightETA", ns)
    for _, file in ipairs({ ... }) do
        assert(loadfile("FlightETA/" .. file .. ".lua"))("FlightETA", ns)
    end
    return ns
end

local function joined(r) return table.concat(r.nodes, ">") end

-- Timings ------------------------------------------------------------------------

test("timings: median of the last 5, per Frequent Flier status", function()
    local T = load("Timings").Timings
    local d = T.Init({})
    for _, s in ipairs({ 100, 10, 50, 60, 70, 80 }) do T.Record(d, { 1, 2 }, false, s) end
    eq(#d.legs["1>2"].base, 5, "last 5 kept")
    eq(T.Trip(d, { 1, 2 }, false), 60)
    local t, est = T.Trip(d, { 1, 2 }, true)
    near(t, 50, 1e-9); eq(est, true)
    T.Record(d, { 1, 2 }, true, 40)
    t, est = T.Trip(d, { 1, 2 }, true)
    eq(t, 40); eq(est, false)
    T.Record(d, { 3, 4 }, true, 60)
    near((T.Trip(d, { 3, 4 }, false)), 72, 1e-9)
end)

test("timings: trips sum legs; spans fill missing legs; reverse is an estimate", function()
    local T = load("Timings").Timings
    local d = T.Init({})
    T.Record(d, { 1, 2 }, false, 30)
    T.Record(d, { 3, 2 }, false, 40)
    local t, est = T.Trip(d, { 1, 2, 3 }, false)
    eq(t, 70); eq(est, true)
    eq(T.Trip(d, { 1, 2, 3, 4 }, false), nil, "no partial sum")
    T.Record(d, { 3, 4, 5 }, false, 90)
    eq(d.spans["3>4>5"].base[1].s, 90)
    eq((T.Trip(d, { 1, 2, 3, 4, 5 }, false)), 160)
end)

test("timings: parts list each leg, span and untimed leg", function()
    local T = load("Timings").Timings
    local d = T.Init({})
    T.Record(d, { 1, 2 }, false, 30)
    T.Record(d, { 3, 2 }, false, 40)
    T.Record(d, { 3, 4, 5 }, false, 90)
    local parts = T.Parts(d, { 1, 2, 3, 4, 5, 6 }, false)
    eq(#parts, 4)
    eq(joined(parts[1]), "1>2"); eq(parts[1].seconds, 30); eq(parts[1].estimated, false); eq(parts[1].span, false)
    eq(joined(parts[2]), "2>3"); eq(parts[2].seconds, 40); eq(parts[2].estimated, true); eq(parts[2].span, false)
    eq(joined(parts[3]), "3>4>5"); eq(parts[3].seconds, 90); eq(parts[3].span, true)
    eq(joined(parts[4]), "5>6"); eq(parts[4].seconds, nil)
    eq((T.Trip(d, { 1, 2, 3, 4, 5 }, false)), 160)
    eq(T.Trip(d, { 1, 2, 3, 4, 5, 6 }, false), nil)
end)

test("timings: parts say why an estimate is one", function()
    local T = load("Timings").Timings
    local d = T.Init({})
    T.Record(d, { 1, 2 }, false, 30)
    T.Record(d, { 3, 2 }, false, 40)
    T.Record(d, { 3, 4 }, true, 50)
    local parts = T.Parts(d, { 1, 2, 3, 4 }, false)
    eq(parts[1].why, nil); eq(parts[2].why, "reverse"); eq(parts[3].why, "ff")
    T.Record(d, { 5, 4 }, true, 60)
    eq(T.Parts(d, { 4, 5 }, false)[1].why, "reverse-ff", "reverse and converted")
end)

test("timings: samples carry the build and date; old bare samples still count", function()
    local T = load("Timings").Timings
    local d = T.Init({})
    d.legs["1>2"] = { base = { 50, 70 } } -- saved before stamps
    T.Record(d, { 1, 2 }, false, 60, { b = "70790", t = 1000 })
    local last = d.legs["1>2"].base[3]
    eq(last.s, 60); eq(last.b, "70790"); eq(last.t, 1000)
    eq(T.Trip(d, { 1, 2 }, false), 60)
end)

test("timings: time format", function()
    local T = load("Timings").Timings
    eq(T.FormatTime(75), "1:15"); eq(T.FormatTime(5), "0:05")
    eq(T.FormatTime(3725), "1:02:05"); eq(T.FormatTime(-3), "0:00")
end)

-- Routes -------------------------------------------------------------------------

test("routes: only under the same discovered set", function()
    local R = load("Routes").Routes
    eq(R.Signature({ 5, 1, 3, 1 }), "1,3,5")
    local d = R.Init({})
    eq(type(d.routes), "table")
    local A = R.Signature({ 1, 3, 5 })
    R.Save(d, A, { 1, 4, 7 })
    eq(R.Init(d).routes[A] ~= nil, true, "Init keeps routes")
    eq(table.concat(R.Get(d, A, 1, 7), ">"), "1>4>7")
    eq(R.Get(d, A, 7, 1), nil)
    eq(R.Get(d, R.Signature({ 1, 3, 5, 9 }), 1, 7), nil, "a new discovery hides it")
    R.Save(d, A, { 1, 7 })
    eq(table.concat(R.Get(d, A, 1, 7), ">"), "1>7")
end)

test("routes: a character's discovered flight masters, per continent", function()
    local R = load("Routes").Routes
    local d = R.Init({})
    eq(next(R.Known(d, "Player-1-A")), nil, "nothing known before a flight map")
    R.SetKnown(d, "Player-1-A", 1, { 25, 23 })
    R.SetKnown(d, "Player-1-A", 0, { 11 })
    R.SetKnown(d, "Player-1-A", 1, { 25, 23, 29 }) -- a new discovery replaces the list
    local k = R.Known(d, "Player-1-A")
    eq(k[29], true); eq(k[11], true); eq(k[38], nil)
    eq(next(R.Known(d, "Player-1-B")), nil, "per character")
    eq(R.Signature(R.KnownList(d, "Player-1-A")), "11,23,25,29")
end)

test("routes: the flight map's unreachable flight masters aren't discovered", function()
    local R = load("Routes").Routes
    local UNREACHABLE = 2
    local nodes = { { nodeID = 38, state = 0 }, { nodeID = 22, state = 1 }, { nodeID = 53, state = UNREACHABLE } }
    eq(table.concat(R.Discovered(nodes, UNREACHABLE), ","), "22,38")
end)

test("routes: cost as seen, per character and Frequent Flier status", function()
    local R = load("Routes").Routes
    local d = R.Init({})
    R.Save(d, "s", { 1, 4, 7 }, { guid = "A", copper = 1000, ff = false })
    local route = R.Get(d, "s", 1, 7)
    eq(R.Cost(route, "A", false), 1000)
    local c, est = R.Cost(route, "A", true)
    eq(c, 500); eq(est, true)
    c, est = R.Cost(route, "B", false)
    eq(c, 1000); eq(est, true, "another character's price")
    R.Save(d, "s", { 1, 4, 7 }, { guid = "B", copper = 900, ff = false })
    eq(R.Cost(R.Get(d, "s", 1, 7), "A", false), 1000, "kept when the route is the same")
    eq(R.Cost(R.Get(d, "s", 1, 7), "B", false), 900)
    R.Save(d, "s", { 1, 7 }, { guid = "B", copper = 800, ff = true })
    eq(R.Cost(R.Get(d, "s", 1, 7), "A", false), 1600, "a new route drops old prices")
    eq(R.Cost({ 1, 7 }, "A", false), nil, "no prices seen")
    R.Save(d, "s", { 1, 7 }, { guid = "A", copper = 800, ff = false })
    eq(select(3, R.Cost(R.Get(d, "s", 1, 7), "A", false)), nil)
    eq(select(3, R.Cost(R.Get(d, "s", 1, 7), "A", true)), "ff")
    eq(select(3, R.Cost(R.Get(d, "s", 1, 7), "C", false)), "other")
end)

test("routes: routes and prices carry the build, date and reaction", function()
    local R = load("Routes").Routes
    local d = R.Init({})
    R.Save(d, "s", { 1, 7 }, { guid = "A", copper = 800, ff = false, reaction = 6 }, { b = "70790", t = 1000 })
    local r = R.Get(d, "s", 1, 7)
    eq(r.b, "70790"); eq(r.t, 1000)
    eq(r.costs.A.b, "70790"); eq(r.costs.A.t, 1000); eq(r.costs.A.reaction, 6)
    eq(R.Cost(r, "A", false), 800)
end)

-- Flight log ----------------------------------------------------------------------

test("flight log: newest last, capped", function()
    local L = load("FlightLog").FlightLog
    local d = L.Init({})
    for i = 1, L.KEEP + 3 do L.Add(d, { nodes = { 1, 2 }, seconds = i }) end
    eq(#d.log, L.KEEP); eq(d.log[1].seconds, 4); eq(d.log[L.KEEP].seconds, L.KEEP + 3)
end)

-- Planner model ------------------------------------------------------------------

local NAMES = { [1] = "Thunder Bluff, Mulgore", [2] = "Camp Taurajo, The Barrens", [3] = "Crossroads, The Barrens",
    [4] = "Ratchet, The Barrens" }
local function nameOf(id) return NAMES[id] or ("#" .. id) end
local function money(c) return c .. "c" end
local function kinds(rows)
    local out = {}
    for i, r in ipairs(rows) do out[i] = r.kind == "stop" and r.name or r.time end
    return table.concat(out, "|")
end

test("planner model: ok route", function()
    local M = load("Timings", "PlannerModel").PlannerModel
    local m = M.Build({ startName = nameOf(1), destName = nameOf(4), route = { 1, 2, 3, 4 }, nameOf = nameOf,
        parts = { { nodes = { 1, 2 }, seconds = 86, estimated = false }, { nodes = { 2, 3 }, seconds = 80, estimated = true, why = "reverse" },
            { nodes = { 3, 4 }, seconds = 52, estimated = false } },
        cost = 297, money = money })
    eq(m.title, "Thunder Bluff to Ratchet"); eq(m.state, "ok"); eq(m.total, "~3:38"); eq(m.cost, "297c"); eq(m.costTip, nil)
    eq(kinds(m.rows), "Thunder Bluff|1:26|Camp Taurajo|~1:20|Crossroads|0:52|Ratchet")
    eq(m.rows[1].full, "Thunder Bluff, Mulgore")
    eq(m.rows[4].tip, "Timed in the other direction only.")
    eq(m.rows[4].from, 2); eq(m.rows[4].to, 3)
end)

test("planner model: span, untimed leg, no price, unknown route", function()
    local M = load("Timings", "PlannerModel").PlannerModel
    local m = M.Build({ startName = nameOf(1), destName = nameOf(4), route = { 1, 2, 3, 4 }, nameOf = nameOf, money = money,
        parts = { { nodes = { 1, 2, 3 }, seconds = 166, estimated = false, span = true }, { nodes = { 3, 4 } } } })
    eq(m.state, "untimed"); eq(m.total, nil); eq(m.cost, nil)
    eq(kinds(m.rows), "Thunder Bluff|2:46|Camp Taurajo|Crossroads|--:--|Ratchet")
    eq(m.rows[3].skipped, true)
    eq(m.rows[5].tip, "Fly this leg to time it.")
    local u = M.Build({ startName = nameOf(1), destName = nameOf(4), nameOf = nameOf, money = money,
        cost = 10, costWhy = "other" })
    eq(u.state, "unknown"); eq(#u.rows, 0); eq(u.cost, nil, "no route, no price")
    local c = M.Build({ startName = nameOf(1), destName = nameOf(2), route = { 1, 2 }, nameOf = nameOf, money = money,
        parts = { { nodes = { 1, 2 }, seconds = 60, estimated = false } }, cost = 10, costWhy = "other" })
    eq(c.cost, "~10c"); eq(c.costTip, "Another character's price; reputation changes it.")
end)

test("planner model: short names", function()
    local M = load("Timings", "PlannerModel").PlannerModel
    eq(M.ShortName("Thunder Bluff, Mulgore"), "Thunder Bluff")
    eq(M.ShortName("Moonglade"), "Moonglade")
    eq(M.ShortName("#1234"), "#1234")
    eq(select("#", M.ShortName("Moonglade")), 1, "one value")
    local tip = M.Build({ startName = "A", destName = "B", route = { 1, 2 }, nameOf = nameOf, money = money,
        parts = { { nodes = { 1, 2 }, seconds = 60, estimated = true, why = "reverse-ff" } } }).rows[2].tip
    eq(tip, "Timed in the other direction only, and converted from the other Frequent Flier status.")
end)

-- Tracker ------------------------------------------------------------------------

-- Stops on a line along x, 1000 yd apart; stopY moves stops 2 and 3 off the line.
local function stops(stopY)
    return {
        [1] = { x = 0, y = 0 },
        [2] = { x = 1000, y = stopY or 0 },
        [3] = { x = 2000, y = stopY or 0 },
        [4] = { x = 3000, y = 0 },
    }
end

-- Flies along y = 0 from x = 0 to toX at 50 yd/s, sampling every 0.25 s from t = 0.
-- skip(n): the n-th sample has no position. Returns every record and the end time.
local function fly(tracker, toX, skip)
    local records, n, t = {}, 0, 0
    while true do
        n = n + 1
        local x = 50 * t
        if x > toX then break end
        local px, py = x, 0
        if skip and skip(n) then px, py = nil, nil end
        for _, r in ipairs(tracker:Sample(t, px, py)) do records[#records + 1] = r end
        t = t + 0.25
    end
    return records, toX / 50
end

test("tracker: legs split at the closest approach to each stop", function()
    local ns = load("Tracker")
    local tr = ns.Tracker.New({ 1, 2, 3, 4 }, stops(), 0)
    local records, tEnd = fly(tr, 3000)
    eq(#records, 2)
    eq(joined(records[1]), "1>2"); near(records[1].seconds, 20, 0.1)
    eq(joined(records[2]), "2>3"); near(records[2].seconds, 20, 0.1)
    local last = tr:Land(tEnd, 3000, 0)
    eq(#last, 1)
    eq(joined(last[1]), "3>4"); near(last[1].seconds, 20, 0.1)
end)

test("tracker: a stop missed by over 100 yd becomes a span, twice in a row too", function()
    local ns = load("Tracker")
    local tr = ns.Tracker.New({ 1, 2, 3, 4 }, stops(150), 0)
    local records, tEnd = fly(tr, 3000)
    eq(#records, 0)
    local last = tr:Land(tEnd, 3000, 0)
    eq(#last, 1)
    eq(joined(last[1]), "1>2>3>4"); near(last[1].seconds, 60, 0.1)
end)

test("tracker: samples without a position are skipped", function()
    local ns = load("Tracker")
    local tr = ns.Tracker.New({ 1, 2, 3, 4 }, stops(), 0)
    local records = fly(tr, 3000, function(n) return n % 3 == 0 end)
    eq(#records, 2)
    near(records[1].seconds, 20, 0.3); near(records[2].seconds, 20, 0.3)
end)

test("tracker: landing away from the last stop records nothing for the last segment", function()
    local ns = load("Tracker")
    local tr = ns.Tracker.New({ 1, 2, 3, 4 }, stops(), 0)
    local _, tEnd = fly(tr, 2700)
    eq(#tr:Land(tEnd, 2700, 0), 0)
    eq(tr:AtEnd(2700, 0), false, "landed short")
    eq(tr:AtEnd(nil, nil), false, "no position")
    local last = stops()[4]
    eq(tr:AtEnd(last.x, last.y), true, "at the last stop")
end)

test("tracker: resume after a login pauses; after a reload the gap counts", function()
    local ns = load("Tracker")
    local tr = ns.Tracker.New({ 1, 2, 3, 4 }, stops(), 0)
    tr:Sample(10, 500, 0)
    local saved = tr:Save(10, 1000)
    eq(ns.Tracker.Resume(saved, stops(), 5, 1300, false):Elapsed(5), 10)
    eq(ns.Tracker.Resume(saved, stops(), 5, 1003, true):Elapsed(5), 13)
    -- The resumed flight still splits its legs.
    local r = ns.Tracker.Resume(saved, stops(), 0, 1300, false)
    eq(table.concat(r:Remaining(), ">"), "1>2>3>4")
end)

test("tracker: a saved flight only resumes for the character that saved it", function()
    local ns = load("Tracker")
    local tr = ns.Tracker.New({ 1, 2, 3, 4 }, stops(), 0)
    local saved = tr:Save(10, 1000, "Player-1-A")
    eq(ns.Tracker.Resume(saved, stops(), 5, 1300, false, "Player-1-B"), nil)
    eq(ns.Tracker.Resume(saved, stops(), 5, 1300, false, "Player-1-A"):Elapsed(5), 10)
end)

test("tracker: a reload's gap is measured exactly when the clock kept running", function()
    local ns = load("Tracker")
    local tr = ns.Tracker.New({ 1, 2, 3, 4 }, stops(), 0)
    local saved = tr:Save(10, 1000)
    -- GetTime() runs on through a /reload: 3.4 s passed, though time() moved by 3.
    near(ns.Tracker.Resume(saved, stops(), 13.4, 1003, true):Elapsed(13.4), 13.4, 1e-9)
end)

test("tracker: a take-off that first heads away from the next stop doesn't pass it", function()
    local ns = load("Tracker")
    local tr = ns.Tracker.New({ 1, 2, 3, 4 }, stops(), 0)
    -- Out 200 yd the wrong way (4 s), back through the start (4 s), then on along x.
    local records, t = {}, 0
    local function at(x)
        for _, r in ipairs(tr:Sample(t, x, 0)) do records[#records + 1] = r end
        t = t + 0.25
    end
    for i = 0, 15 do at(-12.5 * i) end
    for i = 0, 15 do at(-200 + 12.5 * i) end
    while 50 * (t - 8) <= 3000 do at(50 * (t - 8)) end
    eq(#records, 2)
    eq(joined(records[1]), "1>2"); near(records[1].seconds, 28, 0.1)
    eq(joined(records[2]), "2>3"); near(records[2].seconds, 20, 0.1)
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
