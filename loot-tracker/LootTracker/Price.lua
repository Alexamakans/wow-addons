-- Item values. Vendor: what a merchant pays (cached in the store the moment the client
-- knows it). Auction house: AuctionValue's prices, through its global AuctionValueAPI,
-- when that addon is loaded; an item with no AH price falls back to vendor.
local _, ns = ...

local Price = {}
ns.Price = Price

Price.SOURCES = {
    { "vendor", "Vendor", "Vendor" },
    { "ahMed", "Auction house: median now", "AH median" },
    { "ahLow", "Auction house: lowest now", "AH lowest" },
    { "ahWeek", "Auction house: weekly median", "AH week" },
}

local AH_FIELD = { ahMed = "curMed", ahLow = "curLow", ahWeek = "weekMed" }
local AH_CUT = 0.95

-- Pure: the value for a price source given the vendor price and an AH price getter
-- (field -> copper or nil). An item with no AH price uses vendor. With vendorWhenHigher,
-- the AH price after the AH cut is weighed against vendor and the higher one wins.
function Price.Pick(source, vendorWhenHigher, vendor, ah)
    local field = AH_FIELD[source]
    local a = field and ah and ah(field)
    if not a then return vendor end
    if not vendorWhenHigher then return a end
    a = math.floor(a * AH_CUT)
    if vendor and vendor > a then return vendor end
    return a
end

-- Settings from before the vendor option: "best" was AH median weighed against vendor.
function Price.Migrate(settings)
    if settings.priceSource == "best" then settings.priceSource = "ahMed" end
    local known = false
    for _, c in ipairs(Price.SOURCES) do known = known or c[1] == settings.priceSource end
    if not known then settings.priceSource = "ahMed" end
end

local function itemID(itemKey)
    return tonumber(itemKey:match("^(%d+)"))
end

function Price.Vendor(itemKey)
    local id = itemID(itemKey)
    if not id then return nil end
    local known = ns.store and ns.store:VendorPrice(id)
    if known then return known end
    local price = select(11, C_Item.GetItemInfo(id))
    if price and ns.store then ns.store:SetVendorPrice(id, price) end
    return price
end

function Price.HasAuction()
    return type(AuctionValueAPI) == "table" and type(AuctionValueAPI.Price) == "function"
end

-- Value of one item under the chosen price source.
function Price.Of(itemKey)
    local ah
    if Price.HasAuction() then
        ah = function(field)
            local ok, v = pcall(AuctionValueAPI.Price, itemKey, field)
            return ok and v or nil
        end
    end
    return Price.Pick(ns.settings.priceSource, ns.settings.vendorWhenHigher, Price.Vendor(itemKey), ah)
end
