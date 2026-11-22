-- luajit tests/run.lua (from sell-price-each/): the stack count and the line text.
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b) if a ~= b then error(tostring(a) .. " ~= " .. tostring(b), 2) end end

local ns = {}
assert(loadfile("SellPriceEach/Core.lua"))("SellPriceEach", ns)
local function money(c) return c .. "c" end

test("stack count needs a whole stack of two or more", function()
    eq(ns.StackCount(120, 6), 20)
    eq(ns.StackCount(6, 6), nil)
    eq(ns.StackCount(13, 6), nil)
    eq(ns.StackCount(120, 0), nil)
    eq(ns.StackCount(nil, 6), nil)
end)

test("the price of one is appended to the sell price line", function()
    eq(ns.WithEach("Sell Price: 120c", "Sell Price", 120, 6, money), "Sell Price: 120c |cffaaaaaa(20 x 6c)|r")
end)

test("other lines, single items, the min/max header and done lines are left alone", function()
    eq(ns.WithEach("Stack of 20", "Sell Price", 120, 6, money), nil)
    eq(ns.WithEach("Sell Price: 6c", "Sell Price", 6, 6, money), nil)
    eq(ns.WithEach("Sell Price:", "Sell Price", 120, 6, money), nil)
    eq(ns.WithEach("Sell Price: 120c |cffaaaaaa(20 x 6c)|r", "Sell Price", 120, 6, money), nil)
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
