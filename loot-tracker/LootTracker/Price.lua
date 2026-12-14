-- Item values. Vendor: what a merchant pays (cached in the store the moment the client
-- knows it). Auction house: AuctionValue's prices, through its global AuctionValueAPI,
-- when that addon is loaded; an item with no AH price falls back to vendor.
local _, ns = ...

local Price = {}
ns.Price = Price

Price.SOURCES = {
    { "best", "Best of vendor and auction (after AH cut)" },
    { "vendor", "Vendor" },
    { "ahMed", "Auction house: median now" },
    { "ahLow", "Auction house: lowest now" },
    { "ahWeek", "Auction house: weekly median" },
}

local AH_FIELD = { ahMed = "curMed", ahLow = "curLow", ahWeek = "weekMed" }
local AH_CUT = 0.95

-- Pure: the value for a price source given the vendor price and an AH price getter
-- (field -> copper or nil). best = max(vendor, AH median after the AH cut).
function Price.Pick(source, vendor, ah)
    if source == "vendor" then return vendor end
    if source == "best" then
        local a = ah and ah("curMed")
        a = a and math.floor(a * AH_CUT)
        if a and (not vendor or a > vendor) then return a end
        return vendor
    end
    local field = AH_FIELD[source]
    return (field and ah and ah(field)) or vendor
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
    return Price.Pick(ns.settings.priceSource, Price.Vendor(itemKey), ah)
end
