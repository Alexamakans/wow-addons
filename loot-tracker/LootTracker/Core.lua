-- Settings and the saved loot store. Shared helpers, events and settings loading are
-- in Common.lua.
local _, ns = ...
ns.COLOR = "e8c060"

ns.DEFAULTS = {
    showMinimap = true, -- the minimap button
    minimapAngle = 265, -- where it sits on the minimap's edge (degrees)
    sellSource = "curMed",  -- see ns.Price.SELL_SOURCES
    vendorWhenHigher = true, -- use the vendor price when it beats the AH price
    ahCut = true,           -- count AH prices after the AH cut
    allCharacters = false,  -- window: every character's loot, not just this one's
    sessionOnly = false,    -- window: this session only
    showBar = false,        -- the gold per hour bar
    barPoint = "CENTER",
    barX = 0,
    barY = 0,
    windowPoint = "CENTER",
    windowX = 0,
    windowY = 0,
}

-- Settings from before the shared prices: priceSource was one of ahMed, ahLow, ahWeek,
-- vendor (or the older "best"). The AH cut used to apply only with vendorWhenHigher.
local OLD_SOURCE = { ahMed = "curMed", ahLow = "curLow", ahWeek = "weekMed", vendor = "vendor", best = "curMed" }
function ns.MigrateSettings(saved)
    if saved.priceSource == nil then return end
    saved.sellSource = OLD_SOURCE[saved.priceSource]
    saved.ahCut = saved.vendorWhenHigher ~= false
    saved.priceSource = nil
end

ns.OnLoaded(function()
    LootTrackerDB = LootTrackerDB or {}
    ns.store = ns.Store.New(LootTrackerDB)
    ns.session = ns.Store.New({})
    LootTrackerDB.bar = LootTrackerDB.bar or {}
    LootTrackerDB.bar.store = LootTrackerDB.bar.store or {}
    LootTrackerDB.bar.clock = LootTrackerDB.bar.clock or {}
    ns.bar = { store = ns.Store.New(LootTrackerDB.bar.store), clock = ns.Clock.New(LootTrackerDB.bar.clock) }
    LootTrackerDB.filter = LootTrackerDB.filter or {}
    ns.filter = ns.ItemFilter.New(LootTrackerDB.filter)
    ns.itemTree = ns.AHTree.Build(ns.AuctionSubclasses, ns.ITEM_KINDS)
    ns.ItemFilter.Migrate(ns.filter, ns.itemTree, ns.ITEM_KINDS)
end)

-- The gold per hour bar starts over: its loot and its clock.
function ns.BarReset()
    LootTrackerDB.bar.store = {}
    ns.bar.store = ns.Store.New(LootTrackerDB.bar.store)
    ns.bar.clock:Reset()
end

-- The stores a loot goes into: all time, this session, and the bar's unless it's paused.
function ns.LiveStores()
    if ns.bar and ns.bar.clock:Counting() then return { ns.store, ns.session, ns.bar.store } end
    return { ns.store, ns.session }
end

-- The AH's sub-class list for a class, as its own category code asks for it. nil when the
-- client gives nothing (AHTree then uses the generated list).
function ns.AuctionSubclasses(classID)
    if not (C_AuctionHouse and C_AuctionHouse.GetAuctionItemSubClasses) then return nil end
    local ok, list = pcall(C_AuctionHouse.GetAuctionItemSubClasses, classID)
    if ok and type(list) == "table" then return list end
end

function ns.HasAuction()
    return type(AuctionValueAPI) == "table" and type(AuctionValueAPI.Price) == "function"
end

-- An NPC's name from its ID, through the tooltip of a made-up creature GUID: the client
-- fills it in from its cache of creatures you've seen (verified on Forever 2026-12-18, long
-- after leaving the dungeon). Found names are saved. nil when the client doesn't know it
-- (or it's secret); asked again at most once a minute.
local triedNpc = {}
function ns.NpcName(npcID)
    local key = "npc:" .. npcID
    local known = ns.store and ns.store:Name(key)
    if known then return known end
    if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return nil end
    local now = GetTime()
    if triedNpc[npcID] and now - triedNpc[npcID] < 60 then return nil end
    triedNpc[npcID] = now
    local ok, data = pcall(C_TooltipInfo.GetHyperlink, ("unit:Creature-0-0-0-0-%d-0000000000"):format(npcID))
    local line = ok and type(data) == "table" and data.lines and data.lines[1]
    local name = line and line.leftText
    if ns.IsSecret(name) or type(name) ~= "string" or name == "" then return nil end
    if ns.store then ns.store:SetName(key, name) end
    return name
end

-- What a merchant pays for an item, cached in the store the moment the client knows it.
local function storedVendor(itemKey)
    local id = tonumber(itemKey:match("^(%d+)"))
    if not id then return nil end
    local known = ns.store and ns.store:VendorPrice(id)
    if known then return known end
    local price = ns.Price.VendorSell(id)
    if price and ns.store then ns.store:SetVendorPrice(id, price) end
    return price
end

-- What a merchant pays for one item whatever the price settings, copper or nil.
ns.VendorValue = storedVendor

-- Value of one item under the sell price settings, copper or nil.
function ns.Value(itemKey)
    return (ns.Price.Sell(itemKey, ns.settings, storedVendor(itemKey)))
end
