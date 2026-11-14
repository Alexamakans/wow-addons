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
    eq(d.spans["3>4>5"].base[1], 90)
    eq((T.Trip(d, { 1, 2, 3, 4, 5 }, false)), 160)
end)

test("timings: time format", function()
    local T = load("Timings").Timings
    eq(T.FormatTime(75), "1:15"); eq(T.FormatTime(5), "0:05")
    eq(T.FormatTime(3725), "1:02:05"); eq(T.FormatTime(-3), "0:00")
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
