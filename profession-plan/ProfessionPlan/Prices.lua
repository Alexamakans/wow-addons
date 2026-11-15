-- Prices through AuctionValueAPI. Everything is nil without AuctionValue or its data.
local _, ns = ...

local Prices = {}
ns.Prices = Prices

local function api() return AuctionValueAPI end

-- Copper per unit for buying n from the listings: `cost` buys the cheapest `available`
-- (the ladder walk, nil without a ladder), what is short costs `rest` each, and a vendor
-- price below that is used instead. nil when nothing prices it. Pure.
function Prices.ListingUnit(n, cost, available, rest, vendor)
    local unit
    if type(cost) == "number" and type(available) == "number" and available > 0 then
        local short = math.max(0, n - available)
        local extra = rest or cost / available
        unit = (cost + short * extra) / math.max(n, 1)
    else
        unit = rest
    end
    if vendor and (not unit or vendor < unit) then unit = vendor end
    return unit
end

local LISTING_REST = "curHigh" -- what units beyond the listed ones cost

-- A reagent, per unit when buying n of them (default 1): the cheaper of the vendor and
-- the auction price from the reagent source; with "listings", walking the listings.
function Prices.Reagent(itemID, n)
    local a = api()
    if not a then return nil end
    local source = ns.settings.reagentSource
    if source ~= "listings" then return a.UnitCost(itemID, source) end
    n = math.max(1, math.ceil(n or 1))
    local cost, available
    if a.CostFor then cost, available = a.CostFor(itemID, n) end
    return Prices.ListingUnit(n, cost, available, a.Price(itemID, LISTING_REST), a.VendorBuy(itemID))
end

-- A crafted item's sale price, from the sale source.
function Prices.Sale(itemID)
    local a = api()
    return a and a.Price(itemID, ns.settings.saleSource)
end

-- How many the latest scan listed: a number, "none" (the scan missed it) or nil.
function Prices.Listed(itemID)
    local a = api()
    local cur = a and a.Current(itemID)
    if cur == "none" then return "none" end
    return type(cur) == "table" and cur.q or nil
end

-- A recipe item: what a vendor sells it for, else the current low on the auction house.
-- Second result: "vendor" or "AH".
function Prices.RecipeItem(itemID)
    local a = api()
    if not a then return nil end
    local vendor = a.VendorBuy(itemID)
    if vendor then return vendor, "vendor" end
    local ah = a.Price(itemID, "curLow")
    if ah then return ah, "AH" end
end

-- Where a reagent's price comes from, for tooltips: "vendor", "AH" or nil.
function Prices.ReagentSource(itemID)
    local a = api()
    if not a then return nil end
    local vendor = a.VendorBuy(itemID)
    local source = ns.settings.reagentSource
    local ah = a.Price(itemID, source == "listings" and "curLow" or source)
    if vendor and (not ah or vendor <= ah) then return "vendor" end
    if ah then return "AH" end
end

function Prices.LastScan()
    local a = api()
    return a and a.LastScan()
end
