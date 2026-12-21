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

local ns = load("Core", "Odds", "Data", "Skill", "Profit")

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

test("brackets come from the client's live item info, the data only until it loads", function()
    local saved = C_Item
    local info = {
        [9765] = { 4, 2, 15 },     -- Cadet Vest of the Wolf: not in ItemSparse, green armour, level 15
        [206382] = { 4, 2, 10 },   -- Tempest Icon: in ItemSparse, flagged not disenchantable
        [700001] = { 4, 1, 15 },   -- white
        [700002] = { 4, 2, 3 },    -- below item level 5
        [700003] = { 15, 2, 15 },  -- not a weapon or armour
        [9758] = { 4, 2, 12 },     -- Cadet Belt: white in ItemSparse, green live
    }
    local asked = 0
    C_Item = {
        GetItemInfoInstant = function(id) local i = info[id]; if i then return id, nil, nil, nil, nil, i[1] end end,
        GetItemInfo = function(id)
            asked = asked + 1
            local i = info[id]; if i then return "x", "link", i[2], i[3] end
        end,
    }
    eq(ns.DE_ITEMS[9765], nil, "vest in data")
    local b = ns.DE_BRACKETS[ns.BracketOf(9765)]
    assert(b, "vest has no bracket")
    eq(b.class, 4); eq(b.quality, 2); assert(b.minLevel <= 15 and 15 <= b.maxLevel)
    eq(ns.BracketOf(206382), nil, "flagged item")
    eq(ns.BracketOf(700001), nil, "white")
    eq(ns.BracketOf(700002), nil, "level 3")
    eq(ns.BracketOf(700003), nil, "class 15")
    eq(ns.DE_BRACKETS[ns.BracketOf(9758)].quality, 2, "live green beats the data's white")
    -- Whitesoul Helm (rare, level 60 in the data): the data's bracket until the client has it,
    -- then the live one; an unlisted, unloaded item is nil.
    eq(ns.BracketOf(12633), ns.DE_ITEMS[12633], "unloaded uses the data")
    eq(ns.BracketOf(700004), nil, "unloaded and unlisted")
    info[12633] = { 4, 2, 30 }
    local h = ns.DE_BRACKETS[ns.BracketOf(12633)]
    eq(h.quality, 2, "live beats the data"); assert(h.minLevel <= 30 and 30 <= h.maxLevel)
    -- A loaded item's bracket is remembered: asking again doesn't ask the client.
    local before = asked
    for _ = 1, 3 do ns.BracketOf(9765); ns.BracketOf(700001); ns.BracketOf(12633) end
    eq(asked, before, "asked the client again")
    C_Item = saved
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

test("classic odds: every bracket adds up to 1; weapons never give astral essence", function()
    for class, byQuality in pairs(ns.ODDS) do
        for quality, byLevel in pairs(byQuality) do
            for level, rows in pairs(byLevel) do
                local sum = 0
                for _, r in ipairs(rows) do
                    sum = sum + r[1]
                    if class == 2 then
                        assert(r[2] ~= ns.MAT.lesserAstralEssence and r[2] ~= ns.MAT.greaterAstralEssence,
                            "weapon astral essence at " .. quality .. "/" .. level)
                    end
                end
                assert(math.abs(sum - 1) < 1e-9, ("odds %d/%d/%d add up to %s"):format(class, quality, level, sum))
            end
        end
    end
    -- Green weapons 21-25: 75% 1-2 Greater Magic Essence, 15% 4-6 Strange Dust, 10% shard.
    local w = ns.ODDS[2][2][21]
    eq(w[2][2], ns.MAT.greaterMagicEssence); eq(w[2][1], 0.75)
    eq(w[1][2], ns.MAT.strangeDust); eq(w[1][1], 0.15); eq(w[3][1], 0.10)
    eq(ns.ODDS[2][2][26][2][2], ns.MAT.greaterMagicEssence)
    eq(ns.ODDS[4][2][21][2][2], ns.MAT.lesserAstralEssence, "armor keeps it")
    eq(ns.ODDS[2][2][56][1][1], 0.22); eq(ns.ODDS[2][2][56][3][1], 0.03)
end)

test("value range: least and most one disenchant gives", function()
    local o = ns.Outcomes(4, nil, 10) -- dust 1-2 at 100, essence 1-2 at 300
    local prices = { [10940] = 100, [10938] = 300 }
    local lo, hi = ns.ValueRange(o, function(id) return prices[id] end)
    eq(lo, 100); eq(hi, 600)
    lo, hi = ns.ValueRange(o, function(id) if id == 10940 then return 100 end end)
    eq(lo, 0, "unpriced counts 0"); eq(hi, 200)
    eq(ns.ValueRange(o, function() return nil end), nil)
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

local function keysOf(rows)
    local out = {}
    for _, r in ipairs(rows) do out[#out + 1] = r.key end
    return table.concat(out, ",")
end

test("profit: rows by profit, suffixed keys kept apart", function()
    ns.DE_ITEMS[900001] = 4
    local costs = { ["900001"] = 100, ["900001:7"] = 50 }
    local function costOf(k) return costs[k] end
    local function valueOf(b) eq(b, 4); return 120, false end
    local rows = ns.ProfitRows({ "900001", "900001:7", "12345" }, costOf, valueOf, 300, false)
    eq(keysOf(rows), "900001:7,900001")
    eq(rows[1].profit, 70); eq(rows[1].itemID, 900001); eq(rows[1].bracket, 4)
    eq(rows[1].cost, 50); eq(rows[1].value, 120); eq(rows[1].partial, false)
    eq(rows[2].profit, 20)
    costs["900001"] = 200
    eq(keysOf(ns.ProfitRows({ "900001" }, costOf, valueOf, 300, false)), "")
    costs["900001"] = 120 -- profit 0 is not listed
    eq(keysOf(ns.ProfitRows({ "900001" }, costOf, valueOf, 300, false)), "")
    costs["900001"] = nil
    eq(keysOf(ns.ProfitRows({ "900001" }, costOf, valueOf, 300, false)), "")
    ns.DE_ITEMS[900001] = nil
end)

test("profit: ROI order puts the best return per copper first", function()
    ns.DE_ITEMS[900001], ns.DE_ITEMS[900002] = 4, 4
    -- 900001 costs 1000 and gives 1500: profit 500, ROI 0.5. 900002 costs 100: profit 200, ROI 2.
    local costs = { ["900001"] = 1000, ["900002"] = 100 }
    local values = { ["900001"] = 1500, ["900002"] = 300 }
    local function costOf(k) return costs[k] end
    local current
    local function valueOf() return values[current], false end
    local function cost(k) current = k; return costOf(k) end
    local keys = { "900001", "900002" }
    eq(keysOf(ns.ProfitRows(keys, cost, valueOf, 300, false)), "900001,900002")
    local rows = ns.ProfitRows(keys, cost, valueOf, 300, false, "roi")
    eq(keysOf(rows), "900002,900001")
    eq(rows[1].roi, 2); eq(rows[2].roi, 0.5)
    ns.DE_ITEMS[900001], ns.DE_ITEMS[900002] = nil, nil
end)

test("profit: worst and best orders, unknown last", function()
    ns.DE_ITEMS[900001], ns.DE_ITEMS[900002], ns.DE_ITEMS[900003] = 4, 4, 4
    -- cost 100 each. 900001: profit 50, worst -60, best 300. 900002: profit 40, worst 10, best 90.
    -- 900003: profit 60, no range.
    local vals = { ["900001"] = { 150, false, 40, 400 }, ["900002"] = { 140, false, 110, 190 },
        ["900003"] = { 160, false } }
    local current
    local function cost(k) current = k; return 100 end
    local function valueOf() return unpack(vals[current]) end
    local keys = { "900001", "900002", "900003" }
    eq(keysOf(ns.ProfitRows(keys, cost, valueOf, 300, false, "worst")), "900002,900001,900003")
    eq(keysOf(ns.ProfitRows(keys, cost, valueOf, 300, false, "best")), "900001,900002,900003")
    eq(keysOf(ns.ProfitRows(keys, cost, valueOf, 300, false, "nonsense")), "900003,900001,900002")
    ns.DE_ITEMS[900001], ns.DE_ITEMS[900002], ns.DE_ITEMS[900003] = nil, nil, nil
end)

test("refresh queue: materials once, then items once with all their keys", function()
    local rows = {
        { key = "900001", itemID = 900001, bracket = 4 },
        { key = "900001:7", itemID = 900001, bracket = 4 },
        { key = "900002", itemID = 900002, bracket = 5 },
    }
    local outcomes = { [4] = { { itemID = 10940 }, { itemID = 10938 } }, [5] = { { itemID = 10940 }, { itemID = 10978 } } }
    local asked = 0
    local q = ns.RefreshQueue(rows, function(b) asked = asked + 1; return outcomes[b] end)
    eq(asked, 2, "each bracket once")
    local got = {}
    for _, e in ipairs(q) do got[#got + 1] = e.kind .. e.itemID end
    eq(table.concat(got, ","), "mat10940,mat10938,mat10978,item900001,item900002")
    eq(table.concat(q[4].keys, ","), "900001,900001:7")
    eq(#ns.RefreshQueue({}, function() return {} end), 0)
end)

test("live field: low, median or high for the sell source", function()
    local s = { l = 10, m = 20, h = 30 }
    eq(ns.LiveField(s, "curLow"), 10); eq(ns.LiveField(s, "weekLow"), 10)
    eq(ns.LiveField(s, "weekMed"), 20); eq(ns.LiveField(s, "curHigh"), 30)
    eq(ns.LiveField(s, "vendor"), nil); eq(ns.LiveField(nil, "curLow"), nil)
end)

test("profit: unknown value dropped, partial carried", function()
    ns.DE_ITEMS[900001] = 4
    local function costOf() return 10 end
    eq(#ns.ProfitRows({ "900001" }, costOf, function() return nil end, 300, false), 0)
    local rows = ns.ProfitRows({ "900001" }, costOf, function() return 50, true end, 300, false)
    eq(rows[1].partial, true)
    eq(rows[1].worst, nil); eq(rows[1].best, nil)
    rows = ns.ProfitRows({ "900001" }, costOf, function() return 50, false, 5, 90 end, 300, false)
    eq(rows[1].worst, -5); eq(rows[1].best, 80)
    ns.DE_ITEMS[900001] = nil
end)

test("profit: skill filter and show all", function()
    ns.DE_ITEMS[900001] = 44 -- needs 200
    local function costOf() return 10 end
    local function valueOf() return 50 end
    eq(#ns.ProfitRows({ "900001" }, costOf, valueOf, nil, false), 0)
    eq(#ns.ProfitRows({ "900001" }, costOf, valueOf, 199, false), 0)
    eq(#ns.ProfitRows({ "900001" }, costOf, valueOf, 200, false), 1)
    eq(#ns.ProfitRows({ "900001" }, costOf, valueOf, nil, true), 1)
    ns.DE_ITEMS[900001] = nil
end)

test("profit: live auctions skip own and no-buyout, stacks priced per item", function()
    local list = ns.LiveAuctions({
        { auctionID = 1, buyoutAmount = 150, quantity = 2, itemLink = "a", timeLeft = 1 },
        { auctionID = 2, buyoutAmount = 60, quantity = 1 },
        { auctionID = 3, buyoutAmount = 10, quantity = 1, containsOwnerItem = true },
        { auctionID = 4, quantity = 1, bidAmount = 5 },
        { auctionID = 5, buyoutAmount = 0, quantity = 1 },
    }, 100)
    eq(#list, 2)
    eq(list[1].auctionID, 2); eq(list[1].profit, 40); eq(list[1].buyout, 60)
    eq(list[2].auctionID, 1); eq(list[2].profit, 50); eq(list[2].quantity, 2); eq(list[2].link, "a")
end)

test("profit: cheapest profitable skips break-even", function()
    local list = { { auctionID = 1, profit = 0 }, { auctionID = 2, profit = -5 }, { auctionID = 3, profit = 1 } }
    eq(ns.CheapestProfitable(list).auctionID, 3)
    eq(ns.CheapestProfitable({ { profit = 0 } }), nil)
    eq(ns.CheapestProfitable({}), nil)
end)

test("profit: next row", function()
    local rows = { { key = "a" }, { key = "b" }, { key = "c" } }
    eq(ns.NextRow(rows, "b").key, "c")
    eq(ns.NextRow(rows, "c"), nil)
    eq(ns.NextRow(rows, "x"), nil)
end)

test("profit: after a search, move on only when it is settled and nothing is profitable", function()
    local rows = { { key = "a" }, { key = "b" } }
    local good, bad = { { profit = 5 } }, { { profit = -1 } }
    eq(ns.AfterSearch(rows, "a", good, true), nil)
    eq(ns.AfterSearch(rows, "a", bad, true).key, "b")
    eq(ns.AfterSearch(rows, "a", bad, false).key, "b") -- cheapest first: later pages cost more
    eq(ns.AfterSearch(rows, "a", {}, false), nil)      -- results not in yet
    eq(ns.AfterSearch(rows, "a", {}, true).key, "b")
    eq(ns.AfterSearch(rows, "b", bad, true), nil)      -- the last item
    eq(ns.AfterSearch(rows, "x", bad, true).key, "a")  -- no longer listed: start at the top
    eq(ns.AfterSearch({ { key = "x" } }, "x", bad, true), nil)
end)

-- Disenchant button ---------------------------------------------------------------

local WEAPON, ARMOR, TRADE = 2, 4, 7
local de -- { combat, bags = { [bag] = { [slot] = { itemID, quality, class, locked } } }, tags, items }
local dns -- the namespace loaded for these tests
local function setupDE(bags, opts)
    opts = opts or {}
    de = { combat = false, bags = bags, tags = { { id = 1, name = "Crafting" }, { id = 2, name = "Vendor" } },
        items = {}, listeners = {} }
    _G.InCombatLockdown = function() return de.combat end
    _G.ItemLockItems = nil
    _G.ItemTagsAPI = not opts.noItemTags and {
        Tags = function() return de.tags end,
        FindTag = function(name)
            for _, t in ipairs(de.tags) do if t.name:lower() == name:lower() then return t end end
        end,
        ItemTag = function(id)
            for _, t in ipairs(de.tags) do if t.id == de.items[id] then return t end end
        end,
        OnChange = function(fn) de.listeners[#de.listeners + 1] = fn end,
    } or nil
    _G.C_Container = {
        GetContainerNumSlots = function(bag) return de.bags[bag] and 4 or 0 end,
        GetContainerItemInfo = function(bag, slot)
            local it = de.bags[bag] and de.bags[bag][slot]
            return it and { itemID = it[1], quality = it[2], isLocked = it[4] or false } or nil
        end,
    }
    local savedItem = C_Item
    _G.C_Item = setmetatable({ GetItemInfoInstant = function(id)
        for _, slots in pairs(de.bags) do
            for _, it in pairs(slots) do
                if it[1] == id then return id, nil, nil, nil, nil, it[3], 0 end
            end
        end
    end }, { __index = savedItem })
    local onEvent
    local savedFrame = CreateFrame
    _G.CreateFrame = function(_, name)
        local f = { attrs = {}, name = name }
        function f:SetAttribute(k, v) self.attrs[k] = v end
        function f:RegisterForClicks() end
        function f:RegisterEvent() end
        function f:SetScript(n, fn) if n == "OnEvent" then onEvent = fn end end
        function f:Hide() end
        function f:SetShown() end
        return f
    end
    _G.DisenchantValueSettings = nil
    dns = load("Core", "Disenchant")
    _G.CreateFrame = savedFrame
    dns.fire = function(event, ...) onEvent(nil, event, ...) end
    dns.fire("ADDON_LOADED", "DisenchantValue")
    for k, v in pairs(opts.settings or {}) do dns.settings[k] = v end
    dns.Disenchant.Update()
end
local function addTag(name)
    local id = #de.tags + 1
    de.tags[#de.tags + 1] = { id = id, name = name }
    for _, fn in ipairs(de.listeners) do fn() end
    return id
end
local function setTag(item, id)
    de.items[item] = id
    for _, fn in ipairs(de.listeners) do fn() end
end
local function target()
    local a = dns.Disenchant.button.attrs
    return a.type, a["target-bag"], a["target-slot"]
end

test("disenchant tag: a tag named DE unless one is chosen", function()
    setupDE({})
    eq(dns.Disenchant.TagID(), nil, "no DE tag yet")
    local id = addTag("de")
    eq(dns.Disenchant.TagID(), id, "named de, any case")
    dns.settings.disenchantTag = 2
    eq(dns.Disenchant.TagID(), 2, "chosen tag wins")
    table.remove(de.tags, 2)
    eq(dns.Disenchant.TagID(), id, "deleted choice falls back")
    dns.settings.disenchantTag = dns.TagSetting.NONE
    eq(dns.Disenchant.TagID(), nil, "None")
end)

test("disenchant targets the first suitable tagged item", function()
    setupDE({
        [0] = {
            [1] = { 100, 2, WEAPON },        -- not tagged
            [2] = { 101, 1, ARMOR },         -- tagged, white
            [3] = { 102, 2, TRADE },         -- tagged, not gear
            [4] = { 103, 2, ARMOR, true },   -- tagged, locked by the client
        },
        [2] = { [3] = { 104, 3, ARMOR }, [4] = { 105, 2, WEAPON } },
        [1] = { [4] = { 106, 2, WEAPON } },  -- tagged, ItemLock'd
    })
    local id = addTag("DE")
    for _, item in ipairs({ 101, 102, 103, 104, 105, 106 }) do de.items[item] = id end
    _G.ItemLockItems = { [106] = true }
    dns.Disenchant.Update()
    local t, bag, slot = target()
    eq(t, "spell"); eq(bag, 2); eq(slot, 3)
    eq(dns.Disenchant.button.name, "DisenchantValueNext")
    eq(dns.Disenchant.button.attrs.spell, 13262)
    eq(dns.Disenchant.button.attrs.useOnKeyDown, false, "/click sends an up click")
    _G.ItemLockItems = nil
    dns.Disenchant.Update()
    t, bag, slot = target()
    eq(bag, 1, "bag 1 before bag 2 once unlocked"); eq(slot, 4)
end)

test("no target: the button does nothing", function()
    setupDE({ [0] = { [1] = { 100, 2, WEAPON } } })
    addTag("DE")
    eq(target(), nil)
end)

test("without ItemTags the button does nothing", function()
    setupDE({ [0] = { [1] = { 100, 2, WEAPON } } }, { noItemTags = true })
    eq(dns.Disenchant.TagID(), nil)
    eq(target(), nil)
end)

test("in combat the target waits for combat to end", function()
    setupDE({ [0] = { [1] = { 100, 2, WEAPON } } })
    local id = addTag("DE")
    de.combat = true
    setTag(100, id)
    eq(target(), nil, "unchanged in combat")
    de.combat = false
    dns.fire("PLAYER_REGEN_ENABLED")
    local t, bag, slot = target()
    eq(t, "spell"); eq(bag, 0); eq(slot, 1)
end)

print(string.format("%d passed, %d failed", passed, failures))
os.exit(failures == 0 and 0 or 1)
