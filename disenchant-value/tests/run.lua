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

local ns = load("Core", "Odds", "Data", "Skill")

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

test("classic expected value", function()
    local rows = ns.ODDS[4][2][5]  -- armor green 5: dust .8 1-2, essence .2 1-2
    local o, src = ns.Outcomes(4, nil, 10)
    eq(src, "classic")
    local prices = { [10940] = 100, [10938] = 300 }
    local v, partial = ns.ExpectedValue(o, function(id) return prices[id] end)
    eq(v, math.floor(0.8 * 1.5 * 100 + 0.2 * 1.5 * 300)); eq(partial, false)
end)

test("missing price is partial", function()
    local o = ns.Outcomes(4, nil, 10)
    local v, partial = ns.ExpectedValue(o, function(id) if id == 10940 then return 100 end end)
    eq(v, 120); eq(partial, true)
end)

test("no prices gives nil", function()
    local o = ns.Outcomes(4, nil, 10)
    eq(ns.ExpectedValue(o, function() return nil end), nil)
end)

test("learned odds take over at learnMin, not one below", function()
    for _, min in ipairs({ 10, 25 }) do
        local learned = {}
        for i = 1, min do
            local _, src0 = ns.Outcomes(4, learned, min)
            eq(src0, "classic", "cast " .. i)
            ns.Record(learned, 4, { [10940] = 2 })
        end
        local o, src, n = ns.Outcomes(4, learned, min)
        eq(src, "learned"); eq(n, min); eq(#o, 1); eq(o[1].chance, 1)
    end
    local learned = {}
    for i = 1, 9 do ns.Record(learned, 4, { [10940] = 1 }) end
    eq(select(2, ns.Outcomes(4, learned, 10)), "classic")
end)

test("LearnMin prefers the typed value", function()
    ns.settings = { learnMin = 10, learnMinExact = 0 }
    eq(ns.LearnMin(), 10)
    ns.settings.learnMinExact = 37
    eq(ns.LearnMin(), 37)
    eq(ns.SliderLearnMin(37), 40); eq(ns.SliderLearnMin(3), 10); eq(ns.SliderLearnMin(99999), 1000)
    ns.settings = nil
end)

test("record tracks amounts", function()
    local learned = {}
    ns.Record(learned, 4, { [10940] = 1 })
    ns.Record(learned, 4, { [10940] = 3, [10938] = 1 })
    local d = learned[4]
    eq(d.n, 2)
    eq(d.drops[10940].times, 2); eq(d.drops[10940].total, 4)
    eq(d.drops[10940].lo, 1); eq(d.drops[10940].hi, 3)
    local o = ns.Outcomes(4, learned, 2)
    eq(o[1].itemID, 10940); eq(o[1].chance, 1); eq(o[1].avg, 2); eq(o[1].min, 1); eq(o[1].max, 3)
    eq(o[2].chance, 0.5)
end)

test("compare gives the difference or nil", function()
    eq(ns.Compare(2355, 2468), -113)
    eq(ns.Compare(2355, 1500), 855)
    eq(ns.Compare(100, 100), 0)
    eq(ns.Compare(nil, 100), nil)
    eq(ns.Compare(100, nil), nil)
end)

test("skill: thresholds by bracket", function()
    for id in pairs(ns.DE_BRACKETS) do assert(ns.SkillFor(id), "no skill for bracket " .. id) end
    eq(ns.SkillFor(4), 1)     -- armor uncommon 5-15
    eq(ns.SkillFor(338), 25)  -- weapon rare 5-15
    eq(ns.SkillFor(9), 25)    -- armor rare 21-25
    eq(ns.SkillFor(44), 200)  -- armor rare 56-60
    eq(ns.SkillFor(50), 225)  -- armor rare 61-99
    eq(ns.SkillFor(38), 100)  -- armor epic 40-45
    eq(ns.SkillFor(48), 200)  -- armor epic 56-60
    eq(ns.SkillFor(99999), nil)
end)

test("skill: can disenchant", function()
    eq(ns.CanDisenchant(44, 199), false)
    eq(ns.CanDisenchant(44, 200), true)
    eq(ns.CanDisenchant(44, nil), false)
    eq(ns.CanDisenchant(99999, 300), false)
end)

test("skill: enchanting rank", function()
    GetProfessions = function() return 1, 2 end
    GetProfessionInfo = function(i)
        if i == 1 then return "Mining", nil, 120, 150, nil, nil, 186 end
        return "Enchanting", nil, 210, 225, nil, nil, 333
    end
    eq(ns.EnchantingRank(), 210)
    GetProfessions = function() end
    eq(ns.EnchantingRank(), nil)
    GetProfessions, GetProfessionInfo = nil, nil
    eq(ns.EnchantingRank(), nil)
end)

print(string.format("%d passed, %d failed", passed, failures))
os.exit(failures == 0 and 0 or 1)
