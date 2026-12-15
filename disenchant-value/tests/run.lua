-- Offline tests for DisenchantValue. Run: luajit tests/run.lua (from disenchant-value/)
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
    assert(loadfile("DisenchantValue/Common.lua"))("DisenchantValue", ns)
    for _, file in ipairs({ ... }) do
        assert(loadfile("DisenchantValue/" .. file .. ".lua"))("DisenchantValue", ns)
    end
    return ns
end

local ns = load("Core", "Odds", "Data")

local GREEN_BLUE = { 5, 16, 21, 26, 31, 36, 41, 46, 51, 56, 61 }
local PURPLE = { 40, 46, 51, 56, 61 }

test("every bracket's chances add up to 1", function()
    for class, byQuality in pairs(ns.ODDS) do
        for quality, byMin in pairs(byQuality) do
            for min, rows in pairs(byMin) do
                local sum = 0
                for _, r in ipairs(rows) do sum = sum + r[1] end
                assert(math.abs(sum - 1) < 0.001, class .. "/" .. quality .. "/" .. min .. " sums to " .. sum)
            end
        end
    end
end)

test("odds cover every DB2 bracket", function()
    local n = 0
    for _, class in ipairs({ 2, 4 }) do
        for quality, mins in pairs({ [2] = GREEN_BLUE, [3] = GREEN_BLUE, [4] = PURPLE }) do
            for _, min in ipairs(mins) do
                n = n + 1
                local q = ns.ODDS[class] and ns.ODDS[class][quality]
                assert(q and q[min], "missing " .. class .. "/" .. quality .. "/" .. min)
            end
        end
    end
    eq(n, 54)
end)

test("weapons swap dust and essence", function()
    local function chance(rows, id)
        for _, r in ipairs(rows) do if r[2] == id then return r[1] end end
    end
    eq(chance(ns.ODDS[2][2][5], 10938), 0.8)
    eq(chance(ns.ODDS[2][2][5], 10940), 0.2)
    eq(chance(ns.ODDS[4][2][5], 10940), 0.8)
end)

test("DE_ITEMS gives the bracket", function()
    assert(ns.DE_ITEM_COUNT > 3000, "count " .. tostring(ns.DE_ITEM_COUNT))
    local n = 0
    for _, b in pairs(ns.DE_ITEMS) do
        assert(ns.DE_BRACKETS[b], "no bracket " .. tostring(b))
        n = n + 1
        if n >= 20 then break end
    end
    eq(n, 20)
    -- Whitesoul Helm: armor, rare, item level 60
    local b = ns.DE_BRACKETS[ns.DE_ITEMS[12633]]
    assert(b, "Whitesoul Helm missing")
    eq(b.class, 4); eq(b.quality, 3)
    assert(b.minLevel <= 60 and 60 <= b.maxLevel)
end)

print(string.format("%d passed, %d failed", passed, failures))
os.exit(failures == 0 and 0 or 1)
