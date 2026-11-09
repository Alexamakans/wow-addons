-- Craft: the "(+x)" math for the profession window. Pure Lua: touches no WoW globals.
local _, ns = ...

local Craft = {}
ns.Craft = Craft

-- Required, non-zero reagent slots of a C_TradeSkillUI.GetRecipeSchematic result.
function Craft.Slots(schematic)
    local slots = {}
    for _, slot in ipairs(schematic.reagentSlotSchematics) do
        if slot.required and slot.quantityRequired > 0 then
            local itemIDs = {}
            for _, reagent in ipairs(slot.reagents) do
                if reagent.itemID then itemIDs[#itemIDs + 1] = reagent.itemID end
            end
            slots[#slots + 1] = { itemIDs = itemIDs, qty = slot.quantityRequired }
        end
    end
    return slots
end

-- Reagent row (+x): group-owned copies of itemIDs outside the character's own bags.
function Craft.ReagentExtra(store, group, guid, itemIDs)
    local total = 0
    for _, id in ipairs(itemIDs) do total = total + store:Owned(id, group, guid) end
    return total
end

-- Recipe (+x): crafts the group can make beyond the `native` count, limited by the scarcest slot.
function Craft.RecipeExtra(store, group, slots, native)
    if #slots == 0 then return 0 end
    local craftable = math.huge
    for _, slot in ipairs(slots) do
        local owned = 0
        for _, id in ipairs(slot.itemIDs) do owned = owned + store:Owned(id, group) end
        craftable = math.min(craftable, math.floor(owned / slot.qty))
    end
    return math.max(0, craftable - native)
end
