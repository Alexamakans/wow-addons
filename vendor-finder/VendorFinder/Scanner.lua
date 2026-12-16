-- Records the open merchant: who it is, where you stand, and what it sells. Runs when
-- the merchant window opens and again whenever its contents update (item data arriving,
-- the filter changing, the page turning).
local _, ns = ...

local open, scheduled = false, false

local function itemID(i, link)
    local id = GetMerchantItemID and GetMerchantItemID(i)
    if id then return id end
    return link and tonumber(link:match("item:(%d+)"))
end

-- name, price and whether it costs something other than gold, for merchant slot i.
local function slotInfo(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(i)
        if info then return info.name, info.price, info.hasExtendedCost end
        return nil
    end
    local name, _, price, _, _, _, _, extendedCost = GetMerchantItemInfo(i)
    return name, price, extendedCost
end

-- Names that weren't loaded when the merchant was read, recorded when they arrive.
local function storeNames(itemIDs)
    if not ns.store then return end
    for _, id in ipairs(itemIDs) do
        local name = ns.ItemName(id)
        if name then ns.store:SetItemName(id, name) end
    end
end

local function scan()
    scheduled = false
    if not (open and ns.store) then return end
    local guid = UnitGUID("npc")
    if ns.IsSecret(guid) then return end
    local npcID = ns.Store.NpcID(guid)
    if not npcID then return end
    local items = {}
    for i = 1, GetMerchantNumItems() do
        local link = GetMerchantItemLink(i)
        local id = itemID(i, link)
        local name, price, extended = slotInfo(i)
        if id and price then
            items[id] = extended and -1 or price
            name = name or (link and link:match("%[(.-)%]"))
            if name then
                ns.store:SetItemName(id, name)
            elseif not ns.store:ItemName(id) then
                name = ns.ItemName(id, storeNames)
                if name then ns.store:SetItemName(id, name) end
            end
        end
    end
    local where = ns.Position.Player() or {}
    local name = UnitName("npc")
    if not ns.IsSecret(name) then where.name = name end
    ns.store:RecordVendor(ns.Faction(), npcID, where, items, time())
end

-- Updates come in bursts; read the merchant once they settle.
local function queueScan()
    if scheduled or not open then return end
    scheduled = true
    C_Timer.After(0.2, scan)
end

ns.On("MERCHANT_SHOW", function()
    open = true
    queueScan()
end)
ns.On("MERCHANT_UPDATE", queueScan)
ns.On("MERCHANT_FILTER_ITEM_UPDATE", queueScan)
ns.On("MERCHANT_CLOSED", function() open = false end)
