-- What the Sell junk button sells: greys, and items with the sell tag (an ItemTags tag),
-- never anything locked with ItemLock or without a vendor price.
local _, ns = ...
local Junk = {}
ns.Junk = Junk

local BAGS = { 0, 1, 2, 3, 4 }
local GREY = 0

-- slots: { bag, slot, itemID, quality, count, price (each, or nil), locked, noValue }.
-- tagOf(itemID) is the item's tag ID; locks is ItemLock's { [itemID] = true }.
-- Returns the slots to sell, each given value = price * count, most valuable first
-- (then bag and slot order), and their total in copper.
function Junk.Pick(slots, sellTagID, tagOf, locks)
    local list, total = {}, 0
    for _, s in ipairs(slots) do
        local wanted = s.quality == GREY or (sellTagID ~= nil and tagOf(s.itemID) == sellTagID)
        if wanted and not s.locked and not s.noValue and (s.price or 0) > 0 and locks[s.itemID] ~= true then
            s.value = s.price * s.count
            total = total + s.value
            list[#list + 1] = s
        end
    end
    table.sort(list, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    return list, total
end

-- Every item in bags 0 to 4 as Pick takes it. Secret values are skipped.
function Junk.Scan()
    local out = {}
    for _, bag in ipairs(BAGS) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and not ns.IsSecret(id) and not ns.IsSecret(info.quality) and not ns.IsSecret(info.isLocked)
                and not ns.IsSecret(info.stackCount) then
                out[#out + 1] = { bag = bag, slot = slot, itemID = id, quality = info.quality,
                    count = info.stackCount or 1, price = ns.Price.VendorSell(id),
                    locked = info.isLocked, noValue = info.hasNoValue == true }
            end
        end
    end
    return out
end

-- What the button would sell right now, and the total.
function Junk.Current()
    local tagID = ns.TagSetting.Resolve(ns.settings and ns.settings.sellTag or ns.TagSetting.AUTO, "Vendor")
    local locks = type(ItemLockItems) == "table" and ItemLockItems or {}
    return Junk.Pick(Junk.Scan(), tagID, ns.TagSetting.ItemTagID, locks)
end
