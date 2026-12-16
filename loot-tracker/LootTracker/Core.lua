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
    LootTrackerDB.filter = LootTrackerDB.filter or {}
    ns.filter = ns.ItemFilter.New(LootTrackerDB.filter)
    ns.itemTree = ns.AHTree.Build(ns.AuctionSubclasses, ns.ITEM_KINDS)
    ns.ItemFilter.Migrate(ns.filter, ns.itemTree, ns.ITEM_KINDS)
end)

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

-- Value of one item under the sell price settings, copper or nil.
function ns.Value(itemKey)
    return (ns.Price.Sell(itemKey, ns.settings, storedVendor(itemKey)))
end
