-- The bag stacks that could be mailed: bags 0–4 and the reagent bag (not the keyring).
-- Bound, locked (being moved or attached), quest and conjured items are left out;
-- refundable ones are marked.
local _, ns = ...

local Bags = {}
ns.Bags = Bags

local QUEST = Enum and Enum.ItemClass and Enum.ItemClass.Questitem or 12

-- Conjured items can't be mailed. There is no API for it, so read the bag tooltip
-- once per item ID.
local conjured = {}
local function isConjured(bag, slot, id)
    if conjured[id] == nil then
        local found = false
        local data = C_TooltipInfo and C_TooltipInfo.GetBagItem and C_TooltipInfo.GetBagItem(bag, slot)
        local lines = data and data.lines or {}
        for _, line in ipairs(lines) do
            local text = line.leftText
            if text and not ns.IsSecret(text) and text == (ITEM_CONJURED or "Conjured Item") then
                found = true
                break
            end
        end
        -- A tooltip with only its name line hasn't loaded yet: ask again next time.
        if #lines < 2 then return found end
        conjured[id] = found
    end
    return conjured[id]
end

-- Bought from a vendor and still refundable: mailing it asks to give up the refund.
local function isRefundable(bag, slot)
    local info = C_Container.GetContainerItemPurchaseInfo and C_Container.GetContainerItemPurchaseInfo(bag, slot, false)
    return info ~= nil and (info.refundSeconds or 0) > 0
end

function Bags.IDs()
    local ids = {}
    for bag = 0, NUM_BAG_SLOTS or 4 do ids[#ids + 1] = bag end
    local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    if reagent then ids[#ids + 1] = reagent end
    return ids
end

-- A name that wasn't loaded when the bags were read: redraw the preview, which re-reads
-- them while no run is under way (a run's own plan is left alone).
local function nameLoaded()
    if ns.Panel and ns.Panel:IsShown() and not (ns.Run and ns.Run.active) then ns.Panel:Refresh() end
end

function Bags.Read()
    local stacks = {}
    for _, bag in ipairs(Bags.IDs()) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and not info.isBound and not info.isLocked then
                local _, _, _, _, icon, classID, subClassID = C_Item.GetItemInfoInstant(info.itemID)
                if classID ~= QUEST and not isConjured(bag, slot, info.itemID) then
                    stacks[#stacks + 1] = {
                        bag = bag, slot = slot, id = info.itemID, count = info.stackCount or 1,
                        classID = classID, subClassID = subClassID,
                        name = ns.ItemName(info.itemID, nameLoaded) or ("item " .. info.itemID),
                        icon = info.iconFileID or icon,
                        quality = info.quality,
                        refundable = isRefundable(bag, slot),
                    }
                end
            end
        end
    end
    return stacks
end

-- An empty slot in a plain bag (0–4; not the reagent bag or a profession bag), or nil.
function Bags.FreeSlot()
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if (free or 0) > 0 and (family or 0) == 0 then
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                if not C_Container.GetContainerItemInfo(bag, slot) then return bag, slot end
            end
        end
    end
end
