-- Reads bags, bank, equipped items and gold into the store. Events only mark a
-- location dirty; one batched flush (next frame) does the actual reading.
local _, ns = ...
local Scanner = {}
ns.Scanner = Scanner

Scanner.BAGS = { 0, 1, 2, 3, 4, 5, -1 } -- bags, reagent bag, keyring
Scanner.bankOpen = false

local dirty = {}
local scheduled = false

function Scanner.BankIDs()
    local ids = C_Bank and C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character)
    return ids or {}
end

local function contains(list, value)
    for _, v in ipairs(list) do
        if v == value then return true end
    end
    return false
end

local function recordItem(id, link, quality, icon)
    ns.store:SetItemInfo(id, {
        name = link and link:match("%[(.-)%]"),
        quality = quality,
        icon = icon,
        link = link,
    })
end

-- Account-bound items can be mailed to alts, so only soulbound ones count as bound.
local function accountBound(link)
    return link ~= nil and C_Item.IsItemBindToAccount ~= nil and C_Item.IsItemBindToAccount(link) == true
end

local function add(t, id, n) t[id] = (t[id] or 0) + n end

-- Item counts across the given containers, and how many of them are soulbound.
local function readContainers(ids)
    local items, bound = {}, {}
    for _, bag in ipairs(ids) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                local n = info.stackCount or 1
                add(items, info.itemID, n)
                if info.isBound and not accountBound(info.hyperlink) then add(bound, info.itemID, n) end
                recordItem(info.itemID, info.hyperlink, info.quality, info.iconFileID)
            end
        end
    end
    return items, bound
end

-- Equipping binds an item, so everything worn counts as soulbound unless account-bound.
local function readEquipped()
    local items, bound = {}, {}
    for slot = INVSLOT_FIRST_EQUIPPED or 1, 19 do
        local id = GetInventoryItemID("player", slot)
        if id then
            local n = GetInventoryItemCount("player", slot) or 1
            local link = GetInventoryItemLink("player", slot)
            add(items, id, n)
            if not accountBound(link) then add(bound, id, n) end
            recordItem(id, link, C_Item.GetItemQualityByID(id), C_Item.GetItemIconByID(id))
        end
    end
    return items, bound
end

function Scanner:Flush()
    scheduled = false
    local want = dirty
    dirty = {}
    local store, guid, now = ns.store, ns.guid, ns.Now()
    if not (store and guid) then return end
    if want.bags then
        local items, bound = readContainers(Scanner.BAGS)
        store:SetLocation(guid, "bags", items, now, bound)
    end
    if want.bank and Scanner.bankOpen then
        local items, bound = readContainers(Scanner.BankIDs())
        store:SetLocation(guid, "bank", items, now, bound)
    end
    if want.equipped then
        local items, bound = readEquipped()
        store:SetLocation(guid, "equipped", items, now, bound)
    end
    if want.gold then
        store:SetGold(guid, GetMoney())
    end
end

function Scanner:MarkDirty(loc)
    dirty[loc] = true
    if not scheduled then
        scheduled = true
        C_Timer.After(0, function() Scanner:Flush() end)
    end
end

ns.On("PLAYER_LOGIN", function()
    Scanner:MarkDirty("bags")
    Scanner:MarkDirty("equipped")
    Scanner:MarkDirty("gold")
end)

ns.On("BAG_UPDATE", function(bagID)
    if contains(Scanner.BAGS, bagID) then
        Scanner:MarkDirty("bags")
    elseif Scanner.bankOpen and contains(Scanner.BankIDs(), bagID) then
        Scanner:MarkDirty("bank")
    end
end)

ns.On("BANKFRAME_OPENED", function()
    Scanner.bankOpen = true
    Scanner:MarkDirty("bank")
end)

ns.On("BANKFRAME_CLOSED", function()
    Scanner.bankOpen = false
end)

ns.On("PLAYERBANKSLOTS_CHANGED", function() Scanner:MarkDirty("bank") end)
ns.On("BANK_TABS_CHANGED", function() Scanner:MarkDirty("bank") end)
ns.On("PLAYER_EQUIPMENT_CHANGED", function() Scanner:MarkDirty("equipped") end)
ns.On("PLAYER_MONEY", function() Scanner:MarkDirty("gold") end)
