-- Offline tests for LootTracker. Run: luajit tests/run.lua (from loot-tracker/)
-- Store, Source and Price.Pick are pure; the rest needs the client.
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
    assert(loadfile("LootTracker/Common.lua"))("LootTracker", ns)
    for _, file in ipairs({ ... }) do
        assert(loadfile("LootTracker/" .. file .. ".lua"))("LootTracker", ns)
    end
    return ns
end

local ns = load("Store", "Source", "Price")
local Source, Store, Price = ns.Source, ns.Store, ns.Price

test("source keys from GUIDs", function()
    eq(Source.Key("Creature-0-4372-0-1-1234-0000ABCDEF"), "npc:1234")
    eq(Source.Key("Creature-0-4372-0-1-1234-0000ABCDEF", 8613), "npc:1234:8613")
    eq(Source.Key("GameObject-0-4372-0-1-1731-0000ABCDEF", 3365), "obj:1731")
    eq(Source.Key("Player-4372-0ABC"), nil)
    eq(Source.NpcID("npc:1234:8613"), 1234)
    eq(Source.SpellID("npc:1234:8613"), 8613)
    eq(Source.SpellID("npc:1234"), nil)
end)

test("record counts loots, items and drop chances", function()
    local s = Store.New({})
    s:Record("A B", "npc:1", { ["2589"] = 2 }, 0, 100)
    s:Record("A B", "npc:1", { ["2589"] = 1, ["818"] = 1 }, 0, 200)
    s:AddCopper("A B", "npc:1", 37)
    local src = s:Sources("A B")["npc:1"]
    eq(src.loots, 2); eq(src.copper, 37); eq(src.first, 100); eq(src.last, 200)
    eq(src.items["2589"].n, 3); eq(src.items["2589"].k, 2)
    eq(src.items["818"].k, 1)
end)

test("all characters merge without touching the saved data", function()
    local s = Store.New({})
    s:Record("A B", "npc:1", { ["2589"] = 2 }, 5, 100)
    s:Record("C D", "npc:1", { ["2589"] = 1 }, 7, 50)
    local m = s:Sources(nil)["npc:1"]
    eq(m.loots, 2); eq(m.copper, 12); eq(m.first, 50); eq(m.items["2589"].n, 3)
    eq(s:Sources("A B")["npc:1"].items["2589"].n, 2)
    s:Forget(nil, "npc:1")
    eq(s:Sources(nil)["npc:1"], nil)
end)

test("a GUID is counted once, and forgotten after a while", function()
    local s = Store.New({})
    eq(s:Seen("g", 0), false)
    eq(s:Seen("g", 10), true)
    eq(s:Seen("g", 10 + 3600), false)
end)

test("search finds sources by name or by an item they gave", function()
    local s = Store.New({})
    s:Record("A B", "npc:1", { ["2589"] = 1 }, 10, 1)
    s:Record("A B", "npc:2", { ["818"] = 1 }, 0, 1)
    s:Record("A B", "obj:3", {}, 0, 1)
    local names = { ["npc:1"] = "Defias Thug", ["npc:2"] = "Kobold Miner", ["obj:3"] = "Copper Vein" }
    local items = { ["2589"] = "Linen Cloth", ["818"] = "Tigerseye" }
    local function nameOf(k) return names[k] end
    local function itemName(k) return items[k] end
    local function valueOf(k) return k == "818" and 100 or 1 end

    local all = Store.List(s:Sources("A B"), "", nameOf, itemName, valueOf)
    eq(#all, 3); eq(all[1].key, "npc:2"); eq(all[1].value, 100); eq(all[2].value, 11)

    local r = Store.List(s:Sources("A B"), "linen", nameOf, itemName, valueOf)
    eq(#r, 1); eq(r[1].key, "npc:1"); eq(r[1].match, "2589")

    r = Store.List(s:Sources("A B"), "copper", nameOf, itemName, valueOf)
    eq(#r, 1); eq(r[1].key, "obj:3"); eq(r[1].match, nil)
end)

test("price sources", function()
    local ah = function(field) return ({ curMed = 1000, curLow = 800, weekMed = 900 })[field] end
    eq(Price.Pick("vendor", 50, ah), 50)
    eq(Price.Pick("ahLow", 50, ah), 800)
    eq(Price.Pick("ahWeek", 50, ah), 900)
    eq(Price.Pick("best", 50, ah), 950)
    eq(Price.Pick("best", 2000, ah), 2000)
    eq(Price.Pick("ahMed", 50, nil), 50, "no AuctionValue")
    eq(Price.Pick("ahMed", 50, function() return nil end), 50, "no AH price")
    eq(Price.Pick("best", nil, nil), nil)
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
