-- AuctionTotals: one line in Blizzard's Auctions tab, left of Cancel Auction, adding up this
-- character's auctions: Sold (waiting in the mail), Listed (still up) and Total. Parented to
-- the All Auctions list so it shows only with that list (the Bids tab and an opened item use
-- that space). Reads C_AuctionHouse only; writes nothing of Blizzard's.
local _, ns = ...

local line

local function update()
    if not (line and C_AuctionHouse and C_AuctionHouse.GetOwnedAuctions) then return end
    local soldStatus = Enum and Enum.AuctionStatus and Enum.AuctionStatus.Sold or 1
    local sold, listed = ns.Owned.AuctionTotals(C_AuctionHouse.GetOwnedAuctions(), soldStatus)
    local N = NORMAL_FONT_COLOR_CODE or "|cffffd100"
    line:SetText(("%sSold|r %s    %sListed|r %s    %sTotal|r %s"):format(
        N, ns.MoneyText(sold), N, ns.MoneyText(listed), N, ns.MoneyText(sold + listed)))
end

local function build()
    local af = AuctionHouseFrame and AuctionHouseFrame.AuctionsFrame
    if line or not (af and af.AllAuctionsList and af.CancelAuctionButton) then return end
    line = af.AllAuctionsList:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    line:SetPoint("RIGHT", af.CancelAuctionButton, "LEFT", -12, 0)
    line:SetJustifyH("RIGHT")
    af.AllAuctionsList:HookScript("OnShow", update)
    update()
end

ns.On("ADDON_LOADED", function(name)
    if name == "Blizzard_AuctionHouseUI" then build() end
end)
ns.On("AUCTION_HOUSE_SHOW", function() build(); update() end)
ns.On("OWNED_AUCTIONS_UPDATED", update)
ns.On("AUCTION_CANCELED", function() C_Timer.After(0, update) end)
