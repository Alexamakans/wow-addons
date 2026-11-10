-- Vendor buy prices: while a merchant window is open, remember the gold price of
-- every unlimited-stock item, for AuctionValueAPI.VendorBuy and UnitCost.
local _, ns = ...

-- price, stackCount, numAvailable, hasExtendedCost for a merchant slot, from
-- C_MerchantFrame.GetItemInfo (standard client) or GetMerchantItemInfo (classic).
local function slotInfo(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(i)
        if not info then return nil end
        return info.price, info.stackCount, info.numAvailable, info.hasExtendedCost
    end
    local _, _, price, stackCount, numAvailable, _, _, extendedCost = GetMerchantItemInfo(i)
    return price, stackCount, numAvailable, extendedCost
end

local function capture()
    if not ns.db then return end
    local any = false
    for i = 1, GetMerchantNumItems() do
        local price, stackCount, numAvailable, extended = slotInfo(i)
        if price and price > 0 and numAvailable == -1 and not extended then
            local id = GetMerchantItemID(i)
            if id then ns.db:SetVendor(id, math.floor(price / math.max(stackCount or 1, 1))); any = true end
        end
    end
    if any then ns.API.Changed() end
end

ns.On("MERCHANT_SHOW", capture)
ns.On("MERCHANT_UPDATE", capture)
