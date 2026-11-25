-- luajit tests/run.lua (from skyborne-nodes/): pin geometry, the node store, buff checks.
local realPrint = print
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; realPrint("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(got, want, msg)
    if got ~= want then
        error((msg and msg .. " " or "") .. "expected " .. tostring(want) .. ", got " .. tostring(got), 2)
    end
end
local function near(got, want, within, msg)
    if not got or math.abs(got - want) > within then
        error((msg and msg .. " " or "") .. "expected " .. want .. " +- " .. within .. ", got " .. tostring(got), 2)
    end
end

local ns = { OnLoaded = function() end, On = function() end }
for _, f in ipairs({ "Core", "Geometry", "Store", "Learn" }) do
    local chunk = loadfile("SkyborneNodes/" .. f .. ".lua")
    if chunk then chunk("SkyborneNodes", ns) end
end

local Geo = ns.Geo

-- Geometry -----------------------------------------------------------------------

test("one circle gives its centre", function()
    local x, y, slack = ns.Geo.Best({ { 0, 0, 30 } })
    near(x, 0, 1); near(y, 0, 1); near(slack, 30, 1)
end)

test("two overlapping circles", function()
    local x, y, slack = ns.Geo.Best({ { 0, 0, 80 }, { 100, 0, 80 } })
    near(x, 50, 2); near(y, 0, 2); near(slack, 30, 1)
end)

test("circles that don't overlap still give a point between them", function()
    local x, _, slack = ns.Geo.Best({ { 0, 0, 30 }, { 100, 0, 30 } })
    near(x, 50, 2); near(slack, -20, 1)
end)

test("small circle inside a big one", function()
    local x, y = ns.Geo.Best({ { 0, 0, 80 }, { 40, 0, 30 } })
    near(x, 40, 2); near(y, 0, 2)
end)

-- Store --------------------------------------------------------------------------

local Store = ns.Store
local function fresh() return Store.Init({}) end
local function hover(x, y, inst) return { instance = inst or 0, x = x, y = y, kind = "hover", t = 0 } end
local function racial(x, y) return { instance = 0, x = x, y = y, kind = "racial", t = 0 } end
local function count(d, f) return #d.nodes[f or "Horde"] end

test("first observation makes a node", function()
    local d = fresh()
    local node, added = Store.Add(d, "Horde", hover(10, 20), 80)
    eq(added, true); eq(count(d), 1)
    near(node.px, 10, 1); near(node.py, 20, 1)
    eq(node.confirmed, false)
end)

test("hovers from two sides merge", function()
    local d = fresh()
    Store.Add(d, "Horde", hover(0, 0), 80)
    local node = Store.Add(d, "Horde", hover(120, 0), 80)
    eq(count(d), 1); near(node.px, 60, 2)
end)

test("far hovers make two nodes", function()
    local d = fresh()
    Store.Add(d, "Horde", hover(0, 0), 80)
    Store.Add(d, "Horde", hover(200, 0), 80)
    eq(count(d), 2)
end)

test("repeat hover within 10 yd is ignored", function()
    local d = fresh()
    Store.Add(d, "Horde", hover(0, 0), 80)
    local node, added = Store.Add(d, "Horde", hover(5, 0), 80)
    eq(added, false); eq(#node.obs, 1); eq(count(d), 1)
end)

test("racial confirms and pins tight", function()
    local d = fresh()
    Store.Add(d, "Horde", hover(0, 0), 80)
    Store.Add(d, "Horde", hover(120, 0), 80)
    local node = Store.Add(d, "Horde", racial(60, 10), 80)
    eq(count(d), 1); eq(node.confirmed, true)
    if Geo.Dist(node.px, node.py, 60, 10) > 30 then error("pin outside the racial circle") end
    eq(#d.samples, 2)
end)

test("hover prefers the confirmed node", function()
    local d = fresh()
    local confirmed = Store.Add(d, "Horde", racial(0, 0), 80)
    Store.Add(d, "Horde", hover(115, 0), 80) -- too far to fit the confirmed one
    local node = Store.Add(d, "Horde", hover(45, 0), 80)
    eq(node, confirmed)
end)

test("another instance never matches", function()
    local d = fresh()
    Store.Add(d, "Horde", hover(0, 0, 0), 80)
    Store.Add(d, "Horde", hover(0, 0, 1), 80)
    eq(count(d), 2)
end)

test("observation cap keeps the racial", function()
    local d = fresh()
    local node = Store.Add(d, "Horde", racial(0, 0), 80)
    for i = 1, 25 do
        local a = i * 2 * math.pi / 25
        Store.Add(d, "Horde", hover(50 * math.cos(a), 50 * math.sin(a)), 80)
    end
    eq(count(d), 1); eq(#node.obs, 20)
    local racials = 0
    for _, o in ipairs(node.obs) do if o.kind == "racial" then racials = racials + 1 end end
    eq(racials, 1)
end)

test("hover range: default until 5 samples, then max + 10, clamped", function()
    local d = fresh()
    d.samples = { 20, 30, 40, 50 }
    eq(Store.Range(d, 80), 80)
    d.samples[5] = 60
    eq(Store.Range(d, 80), 70)
    d.samples = { 10, 10, 10, 10, 10 }
    eq(Store.Range(d, 80), 40)
    d.samples[6] = 300
    eq(Store.Range(d, 80), 150)
end)

test("no nodes: nothing matches", function()
    local d = fresh()
    eq(Store.Match(d, "Alliance", hover(0, 0), 80), nil)
end)

test("forget removes the node", function()
    local d = fresh()
    local node = Store.Add(d, "Horde", hover(0, 0), 80)
    Store.Add(d, "Horde", hover(500, 0), 80)
    Store.Forget(d, "Horde", node)
    eq(count(d), 1)
    eq(d.nodes.Horde[1] ~= node, true)
end)

-- Racial buff check ----------------------------------------------------------------

test("a fresh, long buff counts", function()
    eq(ns.Learn.BuffFresh({ duration = 3600, expirationTime = 1000 + 3600 }, 1000), true)
end)
test("a short buff doesn't", function()
    eq(ns.Learn.BuffFresh({ duration = 5, expirationTime = 1005 }, 1000), false)
end)
test("an old buff doesn't", function()
    eq(ns.Learn.BuffFresh({ duration = 3600, expirationTime = 900 + 3600 }, 1000), false)
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
