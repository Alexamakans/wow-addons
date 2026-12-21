-- ItemTagsAPI: read-only access to tags for other addons (DisenchantValue's
-- disenchant button, SellAndRepair's sell tag). Tags are { id, name, color }
-- copies, so callers can't change ItemTags' data. Empty until the saved tags load.
local _, ns = ...

local function copy(t)
    return t and { id = t.id, name = t.name, color = t.color } or nil
end

ItemTagsAPI = {}

-- Every tag, in the tag list's order.
function ItemTagsAPI.Tags()
    local out = {}
    for i, t in ipairs(ns.Tags:List()) do out[i] = copy(t) end
    return out
end

-- The item's tag, or nil.
function ItemTagsAPI.ItemTag(itemID)
    return copy(ns.Tags:ItemTag(itemID))
end

-- The tag with this name in any case, or nil.
function ItemTagsAPI.FindTag(name)
    if type(name) ~= "string" then return nil end
    name = name:lower()
    for _, t in ipairs(ns.Tags:List()) do
        if t.name:lower() == name then return copy(t) end
    end
    return nil
end

-- fn() runs after every change to tags or tagged items.
function ItemTagsAPI.OnChange(fn)
    ns.Tags:OnChange(fn)
end
