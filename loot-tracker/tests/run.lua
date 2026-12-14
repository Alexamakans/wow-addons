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

local ns = load("Store", "Source", "Price", "ItemFilter")
local Source, Store, Price, IF = ns.Source, ns.Store, ns.Price, ns.ItemFilter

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

test("item paths follow the auction house tree", function()
    local p = IF.Path(4, 2, 20) -- leather robe files under Chest
    eq(table.concat(p, " "), "equip equip/c4 equip/c4/t5 equip/c4/t5/s2")
    eq(table.concat(IF.Path(4, 0, 11), " "), "equip equip/c4 equip/c4/t11", "rings have no material")
    eq(table.concat(IF.Path(2, 7), " "), "equip equip/c2 equip/c2/g1 equip/c2/g1/s7")
    eq(IF.Path(2, 2)[3], "equip/c2/g3", "bows are ranged")
    eq(IF.Path(2, 99)[3], "equip/c2/g4", "an unknown weapon is miscellaneous")
    eq(table.concat(IF.Path(7, 5), " "), "c7 c7/s5")
    eq(IF.Path(nil), nil)
end)

test("deepest rule wins; toggling a node clears the rules below it", function()
    local f = IF.New({})
    local head, legs = IF.Path(4, 1, 1), IF.Path(4, 1, 7)
    local sword, cloth = IF.Path(2, 7), IF.Path(7, 5)
    local shows = function(p) return IF.ItemShows(f, { path = p }) end
    IF.Toggle(f, "equip/c4/t1"); IF.Toggle(f, "equip/c4/t7")
    eq(shows(head), false); eq(shows(legs), false); eq(shows(sword), true)
    eq(IF.Mixed(f, "equip/c4"), true, "armor partly hidden")
    IF.Toggle(f, "equip") -- hide all equippables
    eq(shows(sword), false); eq(shows(cloth), true)
    eq(next(f.hidden, next(f.hidden)), nil, "child rules cleared")
    IF.Set(f, "equip/c4", true) -- only armor back
    eq(shows(head), true); eq(shows(sword), false)
    IF.Set(f, "equip/c4", false) -- same as the parent: rule dropped
    eq(f.hidden["equip/c4"], nil)
    f.quality[0] = true
    eq(IF.ItemShows(f, { path = cloth, quality = 0 }), false)
    eq(IF.ItemShows(f, { quality = 1 }), true, "unknown class passes")
    IF.Reset(f)
    eq(IF.Active(f), false)
end)

test("filtering keeps loot counts and drops empty sources", function()
    local f = IF.New({})
    local src = {
        ["npc:1"] = { loots = 4, copper = 0, items = { ["1"] = { n = 1, k = 1 }, ["2"] = { n = 3, k = 2 } } },
        ["npc:1:8613"] = { loots = 2, copper = 0, items = { ["2"] = { n = 2, k = 2 } } },
        ["obj:5"] = { loots = 1, copper = 9, items = { ["1"] = { n = 1, k = 1 } } },
    }
    local info = { ["1"] = { path = IF.Path(4, 1, 1) }, ["2"] = { path = IF.Path(7, 5) } }
    local infoOf = function(k) return info[k] end
    eq(IF.Apply(f, src, infoOf), src, "no filter: untouched")
    IF.Toggle(f, "c7")
    local out = IF.Apply(f, src, infoOf)
    eq(out["npc:1"].loots, 4); eq(out["npc:1"].items["2"], nil); eq(out["npc:1"].items["1"].k, 1)
    eq(out["npc:1:8613"], nil, "nothing left")
    eq(out["obj:5"].copper, 9)
    f.money = true
    f.kinds.npc = true
    out = IF.Apply(f, src, infoOf)
    eq(out["npc:1"], nil); eq(out["obj:5"].copper, 0)
    eq(src["npc:1"].items["2"].n, 3, "input untouched")
    eq(IF.Kind("npc:1:8613"), "spell"); eq(IF.Kind("fish:Elwynn"), "fish")
end)

test("the filter tree lists every category, looted or not", function()
    assert(loadfile("LootTracker/ItemTree.lua"))("LootTracker", ns)
    local roots, kids = IF.Tree(ns.ITEM_TREE, { "c99/s1", "equip/c4/t1/s2" })
    eq(roots[1], "equip", "equippable first")
    eq(kids["equip"][1], "equip/c2", "weapons")
    eq(kids["equip"][2], "equip/c4", "armor")
    local slots = 0
    for _ in ipairs(kids["equip/c4"]) do slots = slots + 1 end
    eq(slots > 10, true, "all armor slots, not just looted ones")
    eq(kids["equip/c4/t1"][1], "equip/c4/t1/s1", "head > cloth first")
    eq(kids["c99"][1], "c99/s1", "a looted category the list lacks is added")
    eq(roots[#roots], "c99", "after the generated ones")
    local count = {}
    for _, node in ipairs(ns.ITEM_TREE) do
        eq(count[node], nil, "no repeats: " .. node)
        count[node] = true
        -- Every generated node is one ItemFilter.Path can reach.
        local c, rest = node:match("^c(%d+)(.*)$")
        if c then
            local path = IF.Path(tonumber(c), tonumber(rest:match("s(%d+)")) or 0)
            local ok = false
            for _, n in ipairs(path) do ok = ok or n == node end
            eq(ok, true, "reachable: " .. node)
        end
        local wsub = node:match("^equip/c2/g%d+/s(%d+)$")
        if wsub then
            local path = IF.Path(2, tonumber(wsub))
            eq(path[#path], node, "weapon group matches ItemFilter: " .. node)
        end
        local t, sub = node:match("^equip/c4/t(%d+)/s(%d+)$")
        if t then
            local path = IF.Path(4, tonumber(sub), tonumber(t))
            eq(path[#path], node, "material slot matches ItemFilter: " .. node)
        end
    end
end)

test("weapon rules saved before the hand groups move under them", function()
    local f = IF.New({ hidden = { ["equip/c2/s7"] = true, ["equip/c2/s2"] = false, ["equip/c4"] = true } })
    eq(f.hidden["equip/c2/s7"], nil, "old path gone")
    eq(f.hidden["equip/c2/g1/s7"], true, "one-handed sword")
    eq(f.hidden["equip/c2/g3/s2"], false, "ranged bow")
    eq(f.hidden["equip/c4"], true, "other rules kept")
    eq(IF.Shows(f, IF.Path(2, 7)[4]), false, "still hidden")
end)

test("price sources", function()
    local ah = function(field) return ({ curMed = 1000, curLow = 800, weekMed = 900 })[field] end
    eq(Price.Pick("vendor", true, 50, ah), 50)
    eq(Price.Pick("ahLow", false, 50, ah), 800)
    eq(Price.Pick("ahWeek", false, 50, ah), 900)
    eq(Price.Pick("ahMed", true, 50, ah), 950, "AH after the cut beats vendor")
    eq(Price.Pick("ahMed", true, 2000, ah), 2000, "vendor beats AH")
    eq(Price.Pick("ahLow", true, 780, ah), 780, "vendor beats lowest after the cut")
    eq(Price.Pick("ahMed", false, 2000, ah), 1000, "no vendor weighing")
    eq(Price.Pick("ahMed", true, 50, nil), 50, "no AuctionValue")
    eq(Price.Pick("ahMed", false, 50, function() return nil end), 50, "no AH price")
    eq(Price.Pick("ahMed", true, nil, nil), nil)
    local old = { priceSource = "best" }
    Price.Migrate(old)
    eq(old.priceSource, "ahMed", "old best")
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
