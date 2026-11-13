-- Offline tests for GlobalInventory. Run: luajit tests/run.lua (from global-inventory/)
-- Modules are pure or run against stubs; the real client is only needed for in-game checks.
local failures, passed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

-- Loads the named modules (files under GlobalInventory/) into a fresh ns.
local function load(...)
    local ns = {}
    -- Common.lua (ns.RecipeSlots) only touches the client to create its event frame.
    CreateFrame = CreateFrame or function() return { RegisterEvent = function() end, SetScript = function() end } end
    assert(loadfile("GlobalInventory/Common.lua"))("GlobalInventory", ns)
    for _, file in ipairs({ ... }) do
        assert(loadfile("GlobalInventory/" .. file .. ".lua"))("GlobalInventory", ns)
    end
    return ns
end

-- Store -----------------------------------------------------------------------------
local A = "Player-6951-0000000A"
local B = "Player-6951-0000000B"
local H = "Player-6951-0000000C"
local X = "Player-7000-0000000D"
local G = "6951-Alliance"

local function newStore(data)
    local ns = load("Store")
    local store = ns.Store.New(data or {})
    store:UpdateCharacter(A, { name = "Alice", realmName = "Realm", faction = "Alliance", class = "MAGE" })
    store:UpdateCharacter(B, { name = "Bob", realmName = "Realm", faction = "Alliance", class = "WARRIOR" })
    store:UpdateCharacter(H, { name = "Hog", realmName = "Realm", faction = "Horde", class = "SHAMAN" })
    store:UpdateCharacter(X, { name = "Xan", realmName = "Other", faction = "Alliance", class = "ROGUE" })
    return store, ns
end

test("store: counts per location, scoped to realm + faction", function()
    local store = newStore()
    store:SetLocation(A, "bags", { [2589] = 4 }, 100)
    store:SetLocation(A, "bank", { [2589] = 8 }, 100)
    store:SetLocation(B, "mail", { [2589] = 11 }, 100)
    store:SetLocation(H, "bags", { [2589] = 50 }, 100)
    store:SetLocation(X, "bags", { [2589] = 60 }, 100)
    local total, entries = store:Count(2589, G)
    eq(total, 23)
    eq(#entries, 2)
    local by = {}
    for _, e in ipairs(entries) do by[e.guid] = e end
    eq(by[A].bags, 4); eq(by[A].bank, 8); eq(by[A].total, 12)
    eq(by[B].mail, 11); eq(by[B].total, 11)
    eq(by[H], nil); eq(by[X], nil)
end)

test("store: SetLocation replaces, and the index survives a reload", function()
    local data = {}
    local store, ns = newStore(data)
    store:SetLocation(A, "bags", { [2589] = 4 }, 100)
    store:SetLocation(A, "bags", { [2592] = 1 }, 200)
    eq((store:Count(2589, G)), 0)
    eq((store:Count(2592, G)), 1)
    local ids = store:ItemIDs(G)
    eq(#ids, 1); eq(ids[1], 2592)
    local again = ns.Store.New(data)
    eq((again:Count(2589, G)), 0)
    eq((again:Count(2592, G)), 1)
    eq(#again:ItemIDs(G), 1)
end)

test("store: Count can leave out other characters' soulbound copies", function()
    local store = newStore()
    store:SetLocation(A, "bags", { [10] = 3 }, 100, { [10] = 2 })
    store:SetLocation(B, "bags", { [10] = 4, [11] = 1 }, 100, { [10] = 4, [11] = 1 })
    store:SetLocation(B, "bank", { [10] = 1 }, 100)
    eq((store:Count(10, G)), 8)
    local total, entries = store:Count(10, G, { hideBoundOf = A })
    eq(total, 4) -- Alice's 3, bound or not, and Bob's banked 1
    eq(#entries, 2)
    eq(entries[2].bags, nil); eq(entries[2].bank, 1); eq(entries[2].total, 1)
    eq((store:Count(11, G, { hideBoundOf = A })), 0)
    local _, none = store:Count(11, G, { hideBoundOf = A })
    eq(#none, 0)
end)

test("store: Owned excludes equipped and the given bags", function()
    local store = newStore()
    store:SetLocation(A, "bags", { [2589] = 4 }, 100)
    store:SetLocation(A, "equipped", { [2589] = 1 }, 100)
    store:SetLocation(B, "bank", { [2589] = 3 }, 100)
    eq(store:Owned(2589, G, A), 3)
    eq(store:Owned(2589, G), 7)
end)

test("store: FindByName ignores case and realm suffix, stays in the group", function()
    local store = newStore()
    eq(store:FindByName("bob-SomeRealm", G), B)
    eq(store:FindByName("BOB", G), B)
    store:UpdateCharacter(H, { name = "Bob", realmName = "Realm", faction = "Horde", class = "SHAMAN" })
    eq(store:FindByName("bob", G), B)
    eq(store:FindByName("bob", "6951-Horde"), H)
    eq(store:FindByName("Xan", G), nil)
end)

test("store: FindByName matches full name, and first name only when unique", function()
    local store = newStore()
    store:UpdateCharacter(B, { surname = "Smith" })
    store:UpdateCharacter("Player-6951-0000000E", { name = "Bob", surname = "Jones", realmName = "Realm", faction = "Alliance", class = "ROGUE" })
    eq(store:FindByName("bob smith-SomeRealm", G), B)
    eq(store:FindByName("Bob Jones", G), "Player-6951-0000000E")
    eq(store:FindByName("Bob", G), nil)
    eq(store:FindByName("alice", G), A)
end)

-- Format ----------------------------------------------------------------------------
test("format: breakdown shows first and last name", function()
    local store, ns = newStore()
    store:UpdateCharacter(A, { surname = "Smith" })
    store:SetLocation(A, "bags", { [2589] = 4 }, 100)
    local total, entries = store:Count(2589, G)
    ns = load("Store", "Format")
    local out = ns.Format.TooltipLines(total, entries, store, A, 100)
    eq(out[2][1], "  Alice Smith")
end)

test("format: breakdown", function()
    local Format = load("Format").Format
    local now, SEP = 1000000, " · "
    local fresh = { loc = {
        bags = { items = {}, time = now }, bank = { items = {}, time = now }, mail = { items = {}, time = now } } }
    eq(Format.Breakdown({ bags = 4, bank = 8, total = 12 }, fresh, now, SEP), "bags 4 · bank 8")
    eq(Format.Breakdown({ mail = 11, total = 11 }, fresh, now, SEP), "mail")
    local stale = { loc = { bags = fresh.loc.bags, bank = { items = {}, time = now - 3 * 86400 } } }
    eq(Format.Breakdown({ bags = 4, bank = 8, total = 12 }, stale, now, SEP), "bags 4 · bank 8 (3d)")
    local noBank = { loc = { bags = fresh.loc.bags, mail = fresh.loc.mail } }
    eq(Format.Breakdown({ bags = 4, mail = 2, total = 6 }, noBank, now, SEP), "bags 4 · mail 2")
end)

-- Search ----------------------------------------------------------------------------
test("search: rows sorted by score then name", function()
    local store, ns = newStore()
    ns = load("Store", "Format", "Search")
    local names = { [1] = "Linen Cloth", [2] = "Linen Bandage", [3] = "Cloth Gloves", [4] = "Wool Cloth" }
    local items = {}
    for id, name in pairs(names) do items[id] = 1; store:SetItemInfo(id, { name = name }) end
    store:SetLocation(A, "bags", items, 100)
    local rows = ns.Search.Rows(store, G, "cloth", {}, 100)
    eq(#rows, 3)
    eq(rows[1].name, "Cloth Gloves"); eq(rows[2].name, "Linen Cloth"); eq(rows[3].name, "Wool Cloth")
end)

test("search: items only soulbound on other characters are left out", function()
    local store, ns = newStore()
    ns = load("Store", "Format", "Search")
    store:SetItemInfo(1, { name = "Linen Cloth" }); store:SetItemInfo(2, { name = "Bound Sword" })
    store:SetLocation(A, "bags", { [1] = 1 }, 100)
    store:SetLocation(B, "bags", { [2] = 1 }, 100, { [2] = 1 })
    eq(#ns.Search.Rows(store, G, "", {}, 100), 2)
    local rows = ns.Search.Rows(store, G, "", {}, 100, { hideBoundOf = A })
    eq(#rows, 1); eq(rows[1].name, "Linen Cloth")
end)

-- API -------------------------------------------------------------------------------
test("api: owned with and without my bags", function()
    local store, ns = newStore()
    ns = load("API")
    local id = 2589
    store:SetLocation(A, "bags", { [id] = 2 }, 100)
    store:SetLocation(A, "bank", { [id] = 5 }, 100)
    store:SetLocation(A, "equipped", { [id] = 1 }, 100)
    store:SetLocation(B, "bags", { [id] = 10 }, 100)
    ns.store, ns.group, ns.guid = store, G, A
    ns.API.Install()
    eq(GlobalInventoryAPI.Owned(id), 17)
    eq(GlobalInventoryAPI.Owned(id, { excludeOwnBags = true }), 15)
end)

test("api: holdings per character and location", function()
    local store = newStore()
    local ns = load("API")
    store:SetLocation(A, "bags", { [100] = 3 }, 100)
    store:SetLocation(A, "bank", { [100] = 2 }, 100)
    store:SetLocation(A, "equipped", { [100] = 1 }, 100)
    store:SetLocation(B, "mail", { [100] = 5 }, 100)
    store:SetLocation(X, "bags", { [100] = 9 }, 100)
    local list = ns.API.HoldingsFrom(store, 100, G)
    eq(#list, 2)
    local by = {}
    for _, e in ipairs(list) do by[e.guid] = e end
    eq(by[A].bags, 3); eq(by[A].bank, 2); eq(by[A].mail, 0)
    eq(by[B].mail, 5); eq(by[B].bags, 0)
    eq(by[X], nil)
end)

-- Scanner ---------------------------------------------------------------------------
-- A simulated client: containers, bank, equipment, gold and a queued C_Timer.
local function newGame()
    local game = { bags = {}, bank = { [6] = {} }, bankIDs = { 6 }, equipped = {}, money = 0, timers = {} }
    local function slots(bag)
        local t = game.bags[bag] or game.bank[bag]
        return t, t and t.n or 0
    end
    _G.Enum = { BankType = { Character = 2 } }
    _G.C_Timer = { After = function(_, fn) game.timers[#game.timers + 1] = fn end }
    _G.C_Bank = { FetchPurchasedBankTabIDs = function() return game.bankIDs end }
    _G.C_Container = {
        GetContainerNumSlots = function(bag) return (select(2, slots(bag))) end,
        GetContainerItemInfo = function(bag, slot) return (slots(bag) or {})[slot] end,
    }
    _G.C_Item = { GetItemQualityByID = function() return 1 end, GetItemIconByID = function() return 1 end }
    _G.GetInventoryItemID = function(_, slot) return game.equipped[slot] and game.equipped[slot].id end
    _G.GetInventoryItemCount = function(_, slot) return game.equipped[slot].count end
    _G.GetInventoryItemLink = function(_, slot) return game.equipped[slot].link end
    _G.GetMoney = function() return game.money end
    function game.flush()
        local timers = game.timers
        game.timers = {}
        for _, fn in ipairs(timers) do fn() end
    end
    return game
end

local function newScanner()
    local game = newGame()
    local handlers = {}
    local ns = {}
    assert(loadfile("GlobalInventory/Common.lua"))("GlobalInventory", ns)
    ns.On = function(event, fn) handlers[event] = fn end
    ns.Now = function() return 100 end
    for _, file in ipairs({ "Store", "Scanner" }) do
        assert(loadfile("GlobalInventory/" .. file .. ".lua"))("GlobalInventory", ns)
    end
    ns.store = ns.Store.New({})
    ns.guid = A
    ns.store:UpdateCharacter(A, { name = "Alice", realmName = "Realm", faction = "Alliance" })
    return ns, game, handlers
end

test("scanner: bags include keyring and reagent bag, and nil links still count", function()
    local ns, game, h = newScanner()
    game.bags[0] = { n = 2, { itemID = 2589, stackCount = 5 } }
    game.bags[5] = { n = 1, { itemID = 2592, stackCount = 3, hyperlink = "|cffffffff|Hitem:2592|h[Wool Cloth]|h|r" } }
    game.bags[-1] = { n = 1, { itemID = 6948, stackCount = 1 } }
    h.BAG_UPDATE(0); h.BAG_UPDATE(0)
    eq(#game.timers, 1, "one flush per frame")
    game.flush()
    eq(ns.store:Count(2589, G), 5)
    eq(ns.store:Count(2592, G), 3)
    eq(ns.store:Count(6948, G), 1)
    eq(ns.store:ItemInfo(2589).name, nil)
    eq(ns.store:ItemInfo(2592).name, "Wool Cloth")
    game.bags[0][1].hyperlink = "|cffffffff|Hitem:2589|h[Linen Cloth]|h|r"
    h.BAG_UPDATE(0)
    game.flush()
    eq(ns.store:Count(2589, G), 5)
    eq(ns.store:ItemInfo(2589).name, "Linen Cloth")
end)

test("scanner: soulbound copies are recorded; account-bound and mail aren't", function()
    local ns, game, h = newScanner()
    _G.C_Item.IsItemBindToAccount = function(link) return link == "boa" end
    game.bags[0] = { n = 3, { itemID = 20, stackCount = 1, isBound = true },
        { itemID = 20, stackCount = 2 }, { itemID = 21, stackCount = 1, isBound = true, hyperlink = "boa" } }
    game.equipped[1] = { id = 22, count = 1 }
    h.BAG_UPDATE(0); h.PLAYER_EQUIPMENT_CHANGED()
    game.flush()
    local loc = ns.store:Char(A).loc
    eq(loc.bags.bound[20], 1); eq(loc.bags.bound[21], nil)
    eq(loc.equipped.bound[22], 1)
    _G.C_Item.IsItemBindToAccount = nil
end)

test("scanner: bank only read while open, kept after closing", function()
    local ns, game, h = newScanner()
    game.bank[6] = { n = 1, { itemID = 2589, stackCount = 7 } }
    h.BAG_UPDATE(6); game.flush()
    eq(ns.store:Count(2589, G), 0)
    h.BANKFRAME_OPENED(); game.flush()
    eq(ns.store:Count(2589, G), 7)
    h.BANKFRAME_CLOSED()
    game.bank[6][1].stackCount = 1
    h.BAG_UPDATE(6); game.flush()
    eq(ns.store:Count(2589, G), 7)
end)

-- Mail ------------------------------------------------------------------------------
local function newMail()
    local game = { sending = {}, inbox = {}, hooks = {} }
    _G.hooksecurefunc = function(name, fn) game.hooks[name] = fn end
    _G.GetSendMailItem = function(a)
        local it = game.sending[a]
        if it then return it.name, it.id, 1, it.count, 1 end
    end
    local ns = { Now = function() return 100 end }
    local handlers = {}
    ns.On = function(event, fn) handlers[event] = fn end
    for _, file in ipairs({ "Store", "Mail" }) do
        assert(loadfile("GlobalInventory/" .. file .. ".lua"))("GlobalInventory", ns)
    end
    ns.store = newStore(game.data)
    ns.guid, ns.group = A, G
    return ns, game, handlers
end

test("mail: items sent to my own character appear in their mail", function()
    local ns, game, h = newMail()
    game.sending[1] = { id = 2589, count = 5, name = "Linen Cloth" }
    game.hooks.SendMail("Bob")
    h.MAIL_SEND_SUCCESS()
    eq(ns.store:Count(2589, G), 5)
    game.hooks.SendMail("Bob")
    h.MAIL_FAILED(); h.MAIL_SEND_SUCCESS()
    eq(ns.store:Count(2589, G), 5)
end)

test("mail: sending to strangers or other groups records nothing", function()
    local ns, game, h = newMail()
    game.sending[1] = { id = 2589, count = 5, name = "Linen Cloth" }
    ns.store:UpdateCharacter(B, { name = "Zed", realmName = "Realm", faction = "Alliance" })
    ns.store:UpdateCharacter(X, { name = "Bob", realmName = "Other", faction = "Alliance" })
    for _, who in ipairs({ "Stranger", "Bob-OtherRealm" }) do
        game.hooks.SendMail(who)
        h.MAIL_SEND_SUCCESS()
    end
    eq(ns.store:Count(2589, G), 0)
end)

-- Purchases -------------------------------------------------------------------------
test("purchases: buyouts and commodities count as mail at once; bids and failures don't", function()
    local hooks, handlers = {}, {}
    local results = { { auctionID = 7, itemKey = { itemID = 2589 }, quantity = 5, buyoutAmount = 100, itemLink = "|Hitem:2589|h[Linen Cloth]|h" } }
    _G.C_AuctionHouse = {
        GetNumItemSearchResults = function() return #results end,
        GetItemSearchResultInfo = function(_, i) return results[i] end,
    }
    _G.hooksecurefunc = function(t, name, fn) hooks[name] = fn end
    local ns = { Now = function() return 100 end, On = function(e, fn) handlers[e] = fn end }
    for _, file in ipairs({ "Store", "Purchases" }) do
        assert(loadfile("GlobalInventory/" .. file .. ".lua"))("GlobalInventory", ns)
    end
    ns.store = newStore({})
    ns.store:UpdateCharacter(A, { name = "Alice", realmName = "Realm", faction = "Alliance" })
    ns.guid, ns.group = A, G
    handlers.ITEM_SEARCH_RESULTS_UPDATED({ itemID = 2589 })
    hooks.PlaceBid(7, 50) -- a bid below buyout
    handlers.AUCTION_HOUSE_PURCHASE_COMPLETED(7)
    eq(ns.store:Count(2589, G), 0)
    hooks.PlaceBid(7, 100)
    handlers.AUCTION_HOUSE_PURCHASE_COMPLETED(7)
    eq(ns.store:Count(2589, G), 5)
    handlers.AUCTION_HOUSE_PURCHASE_COMPLETED(7) -- no second count
    eq(ns.store:Count(2589, G), 5)
    hooks.ConfirmCommoditiesPurchase(2592, 20)
    handlers.COMMODITY_PURCHASE_FAILED()
    handlers.COMMODITY_PURCHASE_SUCCEEDED()
    eq(ns.store:Count(2592, G), 0)
    hooks.ConfirmCommoditiesPurchase(2592, 20)
    handlers.COMMODITY_PURCHASE_SUCCEEDED()
    eq(ns.store:Count(2592, G), 20)
    _G.C_AuctionHouse = nil
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
