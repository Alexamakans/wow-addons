-- Offline tests for VendorFinder. Run: luajit tests/run.lua (from vendor-finder/)
-- Store and Find are pure; the real client is only needed for in-game checks.
local failures, passed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

-- Loads the named modules (files under VendorFinder/) into a fresh ns.
local function load(...)
    local ns = {}
    CreateFrame = CreateFrame or function() return { RegisterEvent = function() end, SetScript = function() end } end
    assert(loadfile("VendorFinder/Common.lua"))("VendorFinder", ns)
    for _, file in ipairs({ ... }) do
        assert(loadfile("VendorFinder/" .. file .. ".lua"))("VendorFinder", ns)
    end
    return ns
end

-- Two vendors on continent 0 and one on continent 1, all Alliance; one Horde vendor.
local function sample()
    local ns = load("Store", "Find")
    local data = {}
    local store = ns.Store.New(data)
    store:SetItemName(159, "Refreshing Spring Water")
    store:SetItemName(4540, "Tough Hunk of Bread")
    store:SetItemName(2320, "Coarse Thread")
    store:RecordVendor("Alliance", 1, { name = "Near", mapID = 37, x = 0.5, y = 0.5, continent = 0, wx = 100, wy = 0 },
        { [159] = 25 }, 10)
    store:RecordVendor("Alliance", 2, { name = "Far", mapID = 37, x = 0.1, y = 0.1, continent = 0, wx = 1000, wy = 0 },
        { [159] = 25, [2320] = 10 }, 10)
    store:RecordVendor("Alliance", 3, { name = "Abroad", mapID = 85, x = 0.4, y = 0.4, continent = 1, wx = 0, wy = 0 },
        { [159] = 25 }, 10)
    store:RecordVendor("Alliance", 4, { name = "Indoors" }, { [159] = 25 }, 10)
    store:RecordVendor("Horde", 5, { name = "Orc", mapID = 1, x = 0.5, y = 0.5, continent = 1, wx = 0, wy = 0 },
        { [4540] = 25 }, 10)
    return ns, store, data
end

test("store: npc id from creature GUIDs only", function()
    local ns = load("Store")
    eq(ns.Store.NpcID("Creature-0-1465-0-12345-6929-00004A8B2C"), 6929)
    eq(ns.Store.NpcID("Vehicle-0-1465-0-12345-6930-00004A8B2C"), 6930)
    eq(ns.Store.NpcID("Player-6951-01214A99"), nil)
    eq(ns.Store.NpcID(nil), nil)
end)

test("store: a revisit keeps old items, adds new ones, moves the vendor; factions apart", function()
    local ns, store, data = sample()
    store:RecordVendor("Alliance", 1, { name = "Near", mapID = 37, x = 0.6, y = 0.5, continent = 0, wx = 120, wy = 0 },
        { [4540] = 25 }, 20)
    local v = store:Vendor("Alliance", 1)
    eq(v.items[159], 25); eq(v.items[4540], 25); eq(v.wx, 120); eq(v.seen, 20)
    -- A revisit from inside an instance (no position) keeps the known position.
    store:RecordVendor("Alliance", 1, { name = "Near" }, {}, 30)
    eq(store:Vendor("Alliance", 1).wx, 120)
    eq(store:Vendor("Horde", 1), nil)
    -- Reloading the saved table gives the same answers.
    eq(ns.Store.New(data):Vendor("Alliance", 1).items[4540], 25)
end)

test("find: fuzzy item match, nearest vendor first, other continent and unknown last", function()
    local ns, store = sample()
    local here = { continent = 0, wx = 0, wy = 0 }
    local rows = ns.Find.Items(store, "Alliance", "spring water", here)
    eq(#rows, 1)
    eq(rows[1].itemID, 159); eq(rows[1].name, "Refreshing Spring Water")
    local v = rows[1].vendors
    eq(#v, 4)
    eq(v[1].name, "Near"); eq(v[1].distance, 100); eq(v[1].price, 25)
    eq(v[2].name, "Far"); eq(v[2].distance, 1000)
    eq(v[3].name, "Abroad"); eq(v[3].distance, nil)
    eq(v[4].name, "Indoors"); eq(v[4].distance, nil)
    -- The other faction's vendors never show.
    eq(#ns.Find.Items(store, "Alliance", "bread", here), 0)
    eq(#ns.Find.Items(store, "Horde", "bread", here), 1)
    -- Ranked like GlobalInventory's search: exact beats substring.
    store:SetItemName(1179, "Ice Cold Milk")
    store:RecordVendor("Alliance", 1, { name = "Near" }, { [1179] = 5, [2320] = 10 }, 30)
    rows = ns.Find.Items(store, "Alliance", "coarse thread", here)
    eq(rows[1].itemID, 2320)
    eq(rows[1].vendors[1].name, "Near")
    -- Without a position, vendors are ordered by name.
    rows = ns.Find.Items(store, "Alliance", "Refreshing Spring Water", nil)
    eq(rows[1].vendors[1].name, "Abroad"); eq(rows[1].vendors[1].distance, nil)
    -- Nothing typed: every item the faction's vendors sell, the nearest first, ties by name.
    -- Standing at Far: thread and water are sold right here, milk only at Near.
    rows = ns.Find.Items(store, "Alliance", "  ", { continent = 0, wx = 1000, wy = 0 })
    eq(#rows, 3)
    eq(rows[1].name, "Coarse Thread"); eq(rows[2].name, "Refreshing Spring Water"); eq(rows[3].name, "Ice Cold Milk")
    eq(rows[3].vendors[1].distance, 900)
    -- A typed search keeps the best match first, nearest breaking ties.
    rows = ns.Find.Items(store, "Alliance", "o", { continent = 0, wx = 1000, wy = 0 })
    eq(rows[1].name, "Coarse Thread")
end)

test("find: nearest is the first vendor with a known position", function()
    local ns, store = sample()
    local rows = ns.Find.Items(store, "Alliance", "Refreshing Spring Water", { continent = 2, wx = 0, wy = 0 })
    eq(ns.Find.Nearest(rows[1]).name, "Abroad")
    rows = ns.Find.Items(store, "Alliance", "Refreshing Spring Water", { continent = 0, wx = 900, wy = 0 })
    eq(ns.Find.Nearest(rows[1]).name, "Far")
end)

test("find: /find @First Last item", function()
    local Find = load("Store", "Find").Find
    local name, rest = Find.ParseFor("@Bob Smith refreshing water ")
    eq(name, "Bob Smith"); eq(rest, "refreshing water")
    name, rest = Find.ParseFor("@Bob Smith")
    eq(name, "Bob Smith"); eq(rest, "")
    -- A first name alone isn't a character on Forever.
    eq(Find.ParseFor("@Bob water"), "Bob water") -- the second word is always the surname
    eq(Find.ParseFor("@Bob"), nil)
    eq(Find.ParseFor("water"), nil)
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
