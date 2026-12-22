-- Offline tests for LootTracker. Run: luajit tests/run.lua (from loot-tracker/)
-- Store, Source and the settings migration are pure; the rest needs the client.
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

local ns = load("Core", "Store", "Clock", "Source", "ItemTree", "AHTree", "ItemFilter")
local Source, Store, IF = ns.Source, ns.Store, ns.ItemFilter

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
    s:Record("A B", "npc:1", { ["4306"] = 1 }, 0, 120)
    s:ForgetItem("A B", "npc:1", "2589")
    eq(s:Sources("A B")["npc:1"].items["2589"], nil, "one character's drop removed")
    eq(s:Sources("A B")["npc:1"].items["4306"].n, 1, "other drops stay")
    eq(s:Sources("A B")["npc:1"].loots, 2, "loots still counted")
    eq(s:Sources("C D")["npc:1"].items["2589"].n, 1, "other characters untouched")
    s:ForgetItem(nil, "npc:1", "4306")
    eq(s:Sources(nil)["npc:1"].items["4306"], nil, "every character")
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

local tree = ns.AHTree.Build(nil, ns.ITEM_KINDS)
local function path(c, s, inv) return tree:Path(c, s, inv) end
local function leaf(c, s, inv) local p = path(c, s, inv) return p[#p] end

test("items file like the auction house files them", function()
    eq(table.concat(path(4, 2, 20), " "), "armor armor/s2 armor/s2/t5", "leather robe: Leather > Chest")
    eq(leaf(4, 4, 1), "armor/s4/t1", "plate head")
    eq(leaf(4, 0, 11), "armor/misc/t11", "rings: Miscellaneous > Finger")
    eq(leaf(4, 1, 16), "armor/misc/cloak", "cloaks")
    eq(leaf(4, 6, 14), "armor/misc/s6", "shields")
    eq(leaf(4, 0, 23), "armor/misc/t23", "held in off-hand")
    eq(leaf(4, 8, 28), "armor/relic/s8", "idols")
    eq(table.concat(path(2, 7, 13), " "), "weapons weapons/1h weapons/1h/s7")
    eq(leaf(2, 2, 15), "weapons/ranged/s2", "bows")
    eq(leaf(2, 14, 13), "weapons/misc/other", "generic weapons")
    eq(leaf(11, 2, 18), "containers/ammo/c11s2", "quivers are containers")
    eq(leaf(0, 6, 0), "consumables/enhance/s6", "item enhancements grouped")
    eq(leaf(12, 0, 0), "quest")
    eq(leaf(15, 0, 0), "misc/s0")
    eq(leaf(15, 99, 0), "misc", "a misc sub-class the AH lacks stays in Miscellaneous")
    eq(table.concat(path(13, 0, 0), " "), "other other/c13", "keys aren't on the AH: Other")
    eq(leaf(4, 5, 1), "other/c4", "nor is cosmetic armor")
    eq(path(nil), nil)
end)

test("the menu lists every AH category, looted or not, in the AH's order", function()
    local ids = tree:Ids()
    local at = {}
    for i, id in ipairs(ids) do eq(at[id], nil, "no repeats: " .. id); at[id] = i end
    local roots = {}
    for _, n in ipairs(tree.roots) do roots[#roots + 1] = n.id end
    eq(table.concat(roots, " "), "weapons armor containers consumables tradegoods projectile"
        .. " recipes quest misc other")
    eq(at["armor/s4"] < at["armor/s1"], true, "plate before cloth")
    eq(at["recipes/s0"] > at["recipes/s9"], true, "books last")
    eq(at["consumables/enhance"] > at["consumables/s7"], true, "enhancements after bandages")
    for _, k in ipairs(ns.ITEM_KINDS) do
        eq(at[leaf(k[1], k[2], k[3])] ~= nil, true, "every item kind has a node")
    end
    local fromClient = ns.AHTree.Build(function(c) if c == 7 then return { 5, 1 } end end, {})
    eq(fromClient:Node("tradegoods").kids[1].id, "tradegoods/s5", "the client's list wins")
    local roots2, kids = IF.Tree(ids, { "other/c99" })
    eq(kids["other"][#kids["other"]], "other/c99", "a looted class missing from Other is added")
    eq(roots2[1], "weapons")
end)

test("deepest rule wins; toggling a node clears the rules below it", function()
    local f = IF.New({})
    local head, legs = path(4, 1, 1), path(4, 1, 7)
    local sword, cloth = path(2, 7, 13), path(7, 5, 0)
    local shows = function(p) return IF.ItemShows(f, { path = p }) end
    IF.Toggle(f, "armor/s1/t1"); IF.Toggle(f, "armor/s1/t7")
    eq(shows(head), false); eq(shows(legs), false); eq(shows(sword), true)
    eq(IF.Mixed(f, "armor"), true, "armor partly hidden")
    IF.Toggle(f, "armor") -- hide all armor
    eq(shows(head), false); eq(shows(cloth), true)
    eq(next(f.hidden, next(f.hidden)), nil, "child rules cleared")
    IF.Set(f, "armor/s1", true) -- only cloth back
    eq(shows(head), true); eq(shows(path(4, 2, 1)), false)
    IF.Set(f, "armor/s1", false) -- same as the parent: rule dropped
    eq(f.hidden["armor/s1"], nil)
    f.quality[0] = true
    eq(IF.ItemShows(f, { path = cloth, quality = 0 }), false)
    eq(IF.ItemShows(f, { quality = 1 }), true, "unknown class passes")
    IF.Reset(f)
    eq(IF.Active(f), false)
end)

test("rules saved in the old tree carry over", function()
    local function migrated(hidden)
        local f = IF.New({ hidden = hidden })
        IF.Migrate(f, tree, ns.ITEM_KINDS)
        return f
    end
    local f = migrated({ equip = true })
    eq(f.hidden.weapons, true); eq(f.hidden.armor, true, "equippable: weapons and armor")
    eq(f.tree, 2)
    f = migrated({ ["equip/c4/t1"] = true, ["equip/c4/t7"] = true })
    eq(f.hidden["armor/s1/t1"], true); eq(f.hidden["armor/s4/t7"], true, "head and legs, every material")
    eq(f.hidden.armor, nil); eq(IF.Shows(f, "armor/s1/t5"), true)
    f = migrated({ ["equip/c2/s7"] = true }) -- before the hand groups
    eq(f.hidden["weapons/1h/s7"], true)
    f = migrated({ ["equip/c2"] = true, ["equip/c2/g3"] = false })
    eq(IF.Shows(f, "weapons/1h"), false); eq(IF.Shows(f, "weapons/ranged/s2"), true)
    f = migrated({ c12 = true, ["c7/s5"] = true })
    eq(f.hidden.quest, true); eq(f.hidden["tradegoods/s5"], true)
    f = IF.New({ hidden = { armor = true }, tree = 2 })
    IF.Migrate(f, tree, ns.ITEM_KINDS)
    eq(f.hidden.armor, true, "already migrated: untouched")
end)

test("filtering keeps loot counts and drops empty sources", function()
    local f = IF.New({})
    local src = {
        ["npc:1"] = { loots = 4, copper = 0, items = { ["1"] = { n = 1, k = 1 }, ["2"] = { n = 3, k = 2 } } },
        ["npc:1:8613"] = { loots = 2, copper = 0, items = { ["2"] = { n = 2, k = 2 } } },
        ["obj:5"] = { loots = 1, copper = 9, items = { ["1"] = { n = 1, k = 1 } } },
    }
    local info = { ["1"] = { path = path(4, 1, 1) }, ["2"] = { path = path(7, 5, 0) } }
    local infoOf = function(k) return info[k] end
    eq(IF.Apply(f, src, infoOf), src, "no filter: untouched")
    IF.Toggle(f, "tradegoods")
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

test("received loot lines parse; others don't", function()
    local multi, single = "You receive loot: %sx%d", "You receive loot: %s"
    local link = "|cff1eff00|Hitem:2589::::::::|h[Linen Cloth]|h|r"
    local l, n = Source.ParseReceived("You receive loot: " .. link .. "x3.", multi, single)
    eq(l, link); eq(n, 3)
    l, n = Source.ParseReceived("You receive loot: " .. link .. ".", multi, single)
    eq(l, link); eq(n, 1)
    eq(Source.ParseReceived("You receive item: " .. link .. ".", multi, single), nil)
    eq(Source.ParseReceived(nil, multi, single), nil)
end)

test("what you received is valued apart from what dropped", function()
    local s = Store.New({})
    s:Record("A B", "npc:1", { ["2589"] = 3, ["818"] = 1 }, 10, 1)
    s:AddGot("A B", "npc:1", "2589", 2)
    s:AddGot("A B", "npc:1", "999", 1) -- didn't drop there: ignored
    s:Record("C D", "npc:1", { ["2589"] = 1 }, 0, 2)
    s:AddGot("C D", "npc:1", "2589", 1)
    local valueOf = function(k) return k == "818" and 100 or 5 end
    local src = s:Sources("A B")["npc:1"]
    eq(Store.Value(src, valueOf), 10 + 15 + 100)
    eq(Store.Value(src, valueOf, true), 10 + 10, "money and received items only")
    eq(src.items["999"], nil)
    eq(s:Sources(nil)["npc:1"].items["2589"].g, 3, "merged")
    eq(Store.List(s:Sources("A B"), "", function() return "x" end, function() end, valueOf)[1].mine, 20)
end)

test("settings migrate from priceSource", function()
    local function mig(t) ns.MigrateSettings(t); return t end
    local t = mig({ priceSource = "ahMed", vendorWhenHigher = true })
    eq(t.sellSource, "curMed"); eq(t.ahCut, true)
    t = mig({ priceSource = "ahLow", vendorWhenHigher = false })
    eq(t.sellSource, "curLow"); eq(t.ahCut, false)
    eq(mig({ priceSource = "ahWeek" }).sellSource, "weekMed")
    eq(mig({ priceSource = "vendor" }).sellSource, "vendor")
    eq(mig({ priceSource = "best" }).sellSource, "curMed")
    eq(mig({ priceSource = "junk" }).sellSource, nil)
    eq(mig({ sellSource = "curHigh" }).sellSource, "curHigh", "new settings untouched")
end)

test("clock: counts only after the first loot, and not while paused", function()
    local Clock = ns.Clock
    local saved = {}
    local c = Clock.New(saved)
    c:Tick(50)
    eq(c:Seconds(), 0, "not started")
    c:Start(100)
    c:Tick(160)
    eq(c:Seconds(), 60)
    c:Pause(160)
    eq(c:Counting(), false)
    c:Start(170)
    c:Tick(200)
    eq(c:Seconds(), 60, "paused")
    c:Resume(200)
    c:Tick(230)
    eq(c:Seconds(), 90)
end)

test("clock: time logged out isn't counted, and Reset waits for the next loot", function()
    local Clock = ns.Clock
    local saved = {}
    local c = Clock.New(saved)
    c:Start(0); c:Tick(90)
    local again = Clock.New(saved) -- after a /reload or logging in again
    again:Tick(5000)
    again:Tick(5010)
    eq(again:Seconds(), 100)
    again:Reset()
    again:Tick(6000)
    eq(again:Seconds(), 0)
    again:Start(6000); again:Tick(6030)
    eq(again:Seconds(), 30)
    eq(saved.seconds, 30, "kept in the saved table")
end)

test("clock: a paused clock stays paused after a reload", function()
    local saved = {}
    local c = ns.Clock.New(saved)
    c:Start(0); c:Pause(10)
    local again = ns.Clock.New(saved)
    eq(again:Counting(), false)
    again:Start(20); again:Tick(30); again:Tick(40)
    eq(again:Seconds(), 10)
end)

test("clock: rate per hour", function()
    eq(ns.Clock.Rate(1000, 30), nil, "under a minute")
    eq(ns.Clock.Rate(1000, 3600), 1000)
    eq(ns.Clock.Rate(500, 1800), 1000)
end)

test("bar: value is money plus what you got", function()
    local B = load("Core", "Store", "Clock", "Bar").Bar
    local sources = {
        a = { loots = 2, copper = 100, items = { ["1"] = { n = 3, k = 2, g = 1 }, ["2"] = { n = 1, k = 1 } } },
        b = { loots = 1, copper = 5, items = {} },
    }
    eq(B.Value(sources, function(k) return k == "1" and 10 or 1000 end), 100 + 10 + 5)
end)

test("bar: bag space colour", function()
    local B = load("Core", "Store", "Clock", "Bar").Bar
    eq(B.BagColor(0), "ff4040"); eq(B.BagColor(1), "ff9900"); eq(B.BagColor(5), "ff9900"); eq(B.BagColor(6), nil)
end)

test("bar: headline before loot, in the first minute, then the rate", function()
    local B = load("Core", "Store", "Clock", "Bar").Bar
    local money = function(c) return c .. "c" end
    eq(B.Headline(nil, 0, money), "|cff999999No loot yet|r")
    eq(B.Headline(nil, 500, money), "|cff999999Rate after a minute|r")
    eq(B.Headline(7200, 500, money), "7200c |cffccccccper hour|r")
end)

test("bar: vendor line's rate, or a dash", function()
    local B = load("Core", "Store", "Clock", "Bar").Bar
    local money = function(c) return c .. "c" end
    eq(B.VendorRate(nil, 500, money), "-")
    eq(B.VendorRate(0, 0, money), "-")
    eq(B.VendorRate(7200, 500, money), "7200c |cffccccccper hour|r")
end)

test("vendor value ignores the price settings", function()
    local n = load("Core", "Store")
    n.store = n.Store.New({ vendor = { [7] = 30 } })
    n.settings = { sellSource = "curMed", vendorWhenHigher = false, ahCut = false }
    AuctionValueAPI = { Price = function() return 500 end }
    local value, vendor = n.Value("7"), n.VendorValue("7")
    AuctionValueAPI = nil
    eq(value, 500); eq(vendor, 30)
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
