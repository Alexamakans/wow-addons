-- Owned: what this character has of an item and what buying more would cost. Shared by the
-- shopping panel (AHPanel) and the list view in the /av window.
local _, ns = ...

local Owned = {}
ns.Owned = Owned

-- How many of itemID this character has: GlobalInventory's bags + bank + mail when present,
-- else bags only (the bank-inclusive GetItemCount form is unverified on Forever). A suffixed
-- key counts by its itemID too, an acceptable approximation.
function Owned.Have(itemID)
    local GI = _G.GlobalInventoryAPI
    if GI and GI.Holdings and UnitGUID then
        local me = UnitGUID("player")
        for _, h in ipairs(GI.Holdings(itemID) or {}) do
            if h.guid == me then return (h.bags or 0) + (h.bank or 0) + (h.mail or 0) end
        end
        return 0
    end
    return (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(itemID)) or 0
end

-- Copper to buy `count` of key, and how many are listed (nil when unknown); nil cost when unpriced.
function Owned.Cost(key, count)
    local api = _G.AuctionValueAPI
    if api and api.CostFor then
        local cost, available = api.CostFor(key, count)
        if cost then
            -- The ladder may list fewer than needed: the rest at the unit price (nil when unknown).
            if type(available) == "number" and available < count then
                local unit = ns.Price and ns.Price.Buy(key, "curLow")
                if type(unit) ~= "number" then return nil, available end
                cost = cost + (count - available) * unit
            end
            return cost, available
        end
    end
    local unit = ns.Price and ns.Price.Buy(key, "curLow")
    if type(unit) == "number" then return unit * count end
end

-- Copper of this character's auctions (C_AuctionHouse.GetOwnedAuctions rows): sold, then still
-- listed. On Forever (seen in game 2026-12-20) a listed auction's price is per unit (81 dust
-- show their price per dust), so it counts price x quantity (its buyout, else its current bid);
-- a sold one already shows the whole sale (3 essences at 8s95 show 26s85), counted as is.
-- `soldStatus` is Enum.AuctionStatus.Sold.
function Owned.AuctionTotals(auctions, soldStatus)
    local sold, listed = 0, 0
    for _, a in ipairs(auctions or {}) do
        local qty = a.quantity or 1
        if a.status == soldStatus then
            sold = sold + (a.buyoutAmount or a.bidAmount or 0)
        else
            listed = listed + (a.buyoutAmount or a.bidAmount or 0) * qty
        end
    end
    return sold, listed
end
