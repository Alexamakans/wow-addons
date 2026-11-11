-- The bag stacks that could be mailed: bags 0–4 and the reagent bag (not the keyring).
-- Bound, locked (being moved or attached) and quest items are left out.
local _, ns = ...

local Bags = {}
ns.Bags = Bags

local QUEST = Enum and Enum.ItemClass and Enum.ItemClass.Questitem or 12

function Bags.IDs()
    local ids = {}
    for bag = 0, NUM_BAG_SLOTS or 4 do ids[#ids + 1] = bag end
    local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    if reagent then ids[#ids + 1] = reagent end
    return ids
end

function Bags.Read()
    local stacks = {}
    for _, bag in ipairs(Bags.IDs()) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and not info.isBound and not info.isLocked then
                local _, _, _, _, icon, classID, subClassID = C_Item.GetItemInfoInstant(info.itemID)
                if classID ~= QUEST then
                    stacks[#stacks + 1] = {
                        bag = bag, slot = slot, id = info.itemID, count = info.stackCount or 1,
                        classID = classID, subClassID = subClassID,
                        name = C_Item.GetItemNameByID(info.itemID)
                            or (info.hyperlink and info.hyperlink:match("%[(.-)%]")) or ("item " .. info.itemID),
                        icon = info.iconFileID or icon,
                        quality = info.quality,
                    }
                end
            end
        end
    end
    return stacks
end
