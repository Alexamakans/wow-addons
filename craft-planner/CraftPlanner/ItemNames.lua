-- ns.ItemName(itemID, onLoaded): the item's name, or "item:<id>" while it loads. Each uncached
-- item is requested once; onLoaded (if given) is called when that request's result arrives.
-- Callers redraw from onLoaded and never refresh the whole addon from it.
local _, ns = ...

local requested = {} -- itemID -> true once requested
local waiting = {}   -- itemID -> { [fn] = true }

function ns.ItemName(itemID, onLoaded)
    local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID)
    if name then return name end
    if onLoaded then
        waiting[itemID] = waiting[itemID] or {}
        waiting[itemID][onLoaded] = true
    end
    if not requested[itemID] and C_Item.RequestLoadItemDataByID then
        requested[itemID] = true
        C_Item.RequestLoadItemDataByID(itemID)
    end
    return "item:" .. itemID
end

ns.On("ITEM_DATA_LOAD_RESULT", function(itemID)
    local fns = waiting[itemID]
    if not fns then return end
    waiting[itemID] = nil
    for fn in pairs(fns) do fn() end
end)
