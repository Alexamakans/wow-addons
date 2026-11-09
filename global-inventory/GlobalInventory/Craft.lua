-- Craft: the "(+x)" math for the profession window. Pure Lua: touches no WoW globals.
local _, ns = ...

local Craft = {}
ns.Craft = Craft

-- Required, non-zero reagent slots of a C_TradeSkillUI.GetRecipeSchematic result.
-- Resolved at call time: ns.RecipeSlots lives in Common.lua.
function Craft.Slots(schematic)
    return ns.RecipeSlots(schematic)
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
