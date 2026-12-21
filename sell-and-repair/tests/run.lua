-- Offline tests for SellAndRepair. Run: luajit tests/run.lua (from sell-and-repair/)
-- What gets sold, and whether a slot still holds what was picked.
local failures, passed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

local function load(...)
    local ns = {}
    CreateFrame = CreateFrame or function() return { RegisterEvent = function() end, SetScript = function() end } end
    assert(loadfile("SellAndRepair/Common.lua"))("SellAndRepair", ns)
    for _, file in ipairs({ ... }) do
        assert(loadfile("SellAndRepair/" .. file .. ".lua"))("SellAndRepair", ns)
    end
    return ns
end

local ns = load("Core", "Junk", "Sell")
local Pick = ns.Junk.Pick

local GREY, WHITE, GREEN = 0, 1, 2
local VENDOR = 2 -- the sell tag's ID in these tests
local function slot(bag, s, itemID, quality, count, price, extra)
    local t = { bag = bag, slot = s, itemID = itemID, quality = quality, count = count, price = price }
    for k, v in pairs(extra or {}) do t[k] = v end
    return t
end
local tags = { [200] = VENDOR, [201] = 3 }
local function tagOf(id) return tags[id] end

test("greys are sold, whites only with the sell tag", function()
    local list, total = Pick({
        slot(0, 1, 100, GREY, 1, 50),
        slot(0, 2, 101, WHITE, 1, 70),          -- untagged white
        slot(0, 3, 200, WHITE, 2, 30),          -- sell tag
        slot(0, 4, 201, GREEN, 1, 900),         -- another tag
    }, VENDOR, tagOf, {})
    eq(#list, 2); eq(total, 50 + 60)
    eq(list[1].itemID, 200, "most valuable first"); eq(list[1].value, 60)
    eq(list[2].itemID, 100)
end)

test("ItemLock, client locks and items without a price are never sold", function()
    local list, total = Pick({
        slot(0, 1, 100, GREY, 1, 50),           -- ItemLock'd
        slot(0, 2, 102, GREY, 1, 50, { locked = true }),
        slot(0, 3, 103, GREY, 1, 50, { noValue = true }),
        slot(0, 4, 104, GREY, 1, 0),
        slot(1, 1, 105, GREY, 1, nil),
        slot(1, 2, 106, GREY, 3, 5),
    }, VENDOR, tagOf, { [100] = true })
    eq(#list, 1); eq(list[1].itemID, 106); eq(total, 15)
end)

test("no sell tag sells greys only", function()
    local list = Pick({ slot(0, 1, 200, WHITE, 1, 30), slot(0, 2, 100, GREY, 1, 5) }, nil, tagOf, {})
    eq(#list, 1); eq(list[1].itemID, 100)
end)

test("equal values keep bag order", function()
    local list = Pick({ slot(1, 2, 100, GREY, 1, 5), slot(0, 3, 101, GREY, 1, 5), slot(1, 1, 102, GREY, 1, 5) },
        nil, tagOf, {})
    eq(list[1].itemID, 101); eq(list[2].itemID, 102); eq(list[3].itemID, 100)
end)

test("a slot is sold only while it still holds what was picked", function()
    local still = ns.Sell.StillThere
    local entry = { bag = 0, slot = 1, itemID = 100, count = 3 }
    eq(still(entry, { itemID = 100, stackCount = 3, isLocked = false }), true)
    eq(still(entry, nil), false, "emptied")
    eq(still(entry, { itemID = 101, stackCount = 3, isLocked = false }), false, "another item")
    eq(still(entry, { itemID = 100, stackCount = 2, isLocked = false }), false, "stack split")
    eq(still(entry, { itemID = 100, stackCount = 3, isLocked = true }), false, "picked up")
end)

print(string.format("%d passed, %d failed", passed, failures))
os.exit(failures == 0 and 0 or 1)
