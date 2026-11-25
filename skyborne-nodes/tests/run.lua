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

local ns = { OnLoaded = function() end }
for _, f in ipairs({ "Core", "Geometry", "Store", "Learn" }) do
    local chunk = loadfile("SkyborneNodes/" .. f .. ".lua")
    if chunk then chunk("SkyborneNodes", ns) end
end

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

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
