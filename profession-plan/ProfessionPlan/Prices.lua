-- Prices through AuctionValueAPI. Everything is nil without AuctionValue or its data.
local _, ns = ...

local Prices = {}
ns.Prices = Prices

local function api() return AuctionValueAPI end

-- A reagent: the cheaper of the vendor and the auction price from the reagent source.
function Prices.Reagent(itemID)
    local a = api()
    return a and a.UnitCost(itemID, ns.settings.reagentSource)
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
    local ah = a.Price(itemID, ns.settings.reagentSource)
    if vendor and (not ah or vendor <= ah) then return "vendor" end
    if ah then return "AH" end
end

function Prices.LastScan()
    local a = api()
    return a and a.LastScan()
end
