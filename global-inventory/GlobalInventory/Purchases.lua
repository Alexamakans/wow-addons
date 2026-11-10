-- Auction house purchases: what this character buys is delivered by mail, so it is added
-- to this character's mail as soon as the purchase succeeds, without waiting for the
-- mailbox to be opened. Opening the mailbox replaces the mail count with what is really
-- there, so nothing is counted twice. Bids are not purchases until won; won auctions show
-- up when the mailbox is next opened.
local _, ns = ...

local Purchases = {}
ns.Purchases = Purchases

local auctions = {} -- auctionID -> { itemID, quantity, buyout, link } from item search results
local bought = {}   -- auctionID -> auction: buyouts placed, awaiting confirmation
local commodity     -- { itemID, quantity }: a commodity purchase awaiting confirmation

local function add(itemID, quantity, link)
    if not (ns.store and ns.guid and itemID and quantity and quantity > 0) then return end
    if link then
        ns.store:SetItemInfo(itemID, { name = link:match("%[(.-)%]"), link = link })
    end
    ns.store:AddToLocation(ns.guid, "mail", { [itemID] = quantity }, ns.Now())
end

-- Remembers every listed auction of an item as its search results arrive, so a buyout
-- can be matched to its item and quantity.
local function cacheResults(itemKey)
    if not (itemKey and C_AuctionHouse.GetNumItemSearchResults) then return end
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(itemKey) or 0 do
        local r = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
        if r and r.auctionID and r.buyoutAmount then
            auctions[r.auctionID] = {
                itemID = r.itemKey and r.itemKey.itemID or itemKey.itemID,
                quantity = r.quantity, buyout = r.buyoutAmount, link = r.itemLink,
            }
        end
    end
end

-- A bid of at least the buyout price is a buyout.
local function placeBid(auctionID, amount)
    local a = auctions[auctionID]
    if a and amount and amount >= a.buyout then bought[auctionID] = a end
end

local function completed(auctionID)
    local a = bought[auctionID]
    bought[auctionID] = nil
    if a then add(a.itemID, a.quantity, a.link) end
end

ns.On("ITEM_SEARCH_RESULTS_UPDATED", cacheResults)
ns.On("ITEM_SEARCH_RESULTS_ADDED", cacheResults)
ns.On("AUCTION_HOUSE_PURCHASE_COMPLETED", completed)
ns.On("AUCTION_HOUSE_CLOSED", function() auctions = {} end)

ns.On("COMMODITY_PURCHASE_SUCCEEDED", function()
    local c = commodity
    commodity = nil
    if c then add(c.itemID, c.quantity) end
end)
ns.On("COMMODITY_PURCHASE_FAILED", function() commodity = nil end)

if C_AuctionHouse then
    hooksecurefunc(C_AuctionHouse, "PlaceBid", placeBid)
    hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(itemID, quantity)
        commodity = { itemID = itemID, quantity = quantity }
    end)
end
