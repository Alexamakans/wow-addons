-- Extra: the "(+x)" math for the profession window. Pure Lua: touches no WoW globals.
-- `owned(itemID)` is a callback giving the count the caller wants included.
local _, ns = ...

local Extra = {}
ns.Extra = Extra

function Extra.Suffix(x)
    if not x or x <= 0 then return "" end
    return " |cff7fd47f(+" .. x .. ")|r"
end

-- Inserts the suffix right after a leading have/need count ("2/6 Linen" -> "2/6 (+15) Linen").
function Extra.WithReagentSuffix(baseText, x)
    local suffix = Extra.Suffix(x)
    if suffix == "" then return baseText end
    local count = baseText:match("^%d+/%d+")
    if not count then return baseText .. suffix end
    return count .. suffix .. baseText:sub(#count + 1)
end

-- Reagent row (+x): owned copies of itemIDs.
function Extra.ReagentExtra(owned, itemIDs)
    local total = 0
    for _, id in ipairs(itemIDs) do total = total + owned(id) end
    return total
end

-- Recipe (+x): crafts the owned stock allows beyond the `native` count, limited by the scarcest slot.
function Extra.RecipeExtra(owned, slots, native)
    if #slots == 0 then return 0 end
    local craftable = math.huge
    for _, slot in ipairs(slots) do
        local total = 0
        for _, id in ipairs(slot.itemIDs) do total = total + owned(id) end
        craftable = math.min(craftable, math.floor(total / slot.qty))
    end
    return math.max(0, craftable - native)
end
