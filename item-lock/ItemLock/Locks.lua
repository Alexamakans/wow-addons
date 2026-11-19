-- Locked items: account-wide, by item ID, in ItemLockItems[itemID] = true.
local _, ns = ...
local Locks = {}
ns.Locks = Locks

local items       -- ItemLockItems once loaded
local listeners = {}

ns.OnLoaded(function()
    ItemLockItems = ItemLockItems or {}
    items = ItemLockItems
end)

local function changed()
    for _, fn in ipairs(listeners) do fn() end
end

-- fn runs after every change to the locks.
function Locks:OnChange(fn)
    listeners[#listeners + 1] = fn
end

function Locks:IsLocked(itemID)
    return itemID ~= nil and items ~= nil and items[itemID] == true
end

function Locks:Set(itemID, locked)
    if itemID == nil or items == nil or self:IsLocked(itemID) == (locked and true or false) then return end
    items[itemID] = locked and true or nil
    changed()
end

-- Flips the lock; returns whether the item is now locked.
function Locks:Toggle(itemID)
    if itemID == nil or items == nil then return false end
    self:Set(itemID, not self:IsLocked(itemID))
    return self:IsLocked(itemID)
end

-- The locked item IDs, ascending.
function Locks:List()
    local list = {}
    for id in pairs(items or {}) do list[#list + 1] = id end
    table.sort(list)
    return list
end

function Locks:Count()
    return #self:List()
end
