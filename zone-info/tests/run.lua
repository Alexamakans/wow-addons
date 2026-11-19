-- luajit tests/run.lua (from zone-info/): the generated zone data, and the map label.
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

-- Zone data -----------------------------------------------------------------------

local function zones()
    local ns = {}
    assert(loadfile("ZoneInfo/Zones.lua"))("ZoneInfo", ns)
    return ns.Zones
end

local function zone(z, id, f, min, max)
    local e = z[id]
    assert(e, "no entry for " .. id)
    eq(e.f, f, id .. " faction")
    eq(e.min, min, id .. " min")
    eq(e.max, max, id .. " max")
end

test("every zone map has an entry", function()
    local n = 0
    for _ in pairs(zones()) do n = n + 1 end
    eq(n, 51)
end)

test("factions and level ranges", function()
    local z = zones()
    zone(z, 1411, "H", 1, 14)   -- Durotar
    zone(z, 1429, "A", 1, 14)   -- Elwynn Forest
    zone(z, 1434, "C", 28, 50)  -- Stranglethorn Vale
    zone(z, 1425, "C", 38, 54)  -- The Hinterlands ("Hinterlands" in the Group Finder)
    zone(z, 2548, "C", 33, 54)  -- Riverglades
    zone(z, 2482, "C", 55, 60)  -- Mount Hyjal
    zone(z, 1454, "H", nil, nil) -- Orgrimmar
    zone(z, 1450, "C", nil, nil) -- Moonglade
    zone(z, 2521, "C", 1, 14)   -- Zephras Isle
    zone(z, 2665, "C", 1, 14)   -- Zephras Isle, the map without area data
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
