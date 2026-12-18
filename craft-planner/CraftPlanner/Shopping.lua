-- Hands this character's buys to AuctionValue's Shopping panel as the "Craft queue" source.
-- Without AuctionValue nothing is registered and nothing is shown.
local _, ns = ...

-- "×36", plus who else it's for: " for Ana Smith" when it's all theirs,
-- " (6 for Ana Smith)" when some is mine; several others are counted, not named.
local function needText(buy)
    local text = "×" .. math.floor(buy.count)
    local others, n = buy.others or {}, 0
    for _, o in ipairs(others) do n = n + o.count end
    if #others == 0 then return text end
    local whom = #others == 1 and (ns.State.NameOf(others[1].guid) or "?") or (#others .. " characters")
    if n >= buy.count then return text .. " for " .. whom end
    return text .. " (" .. math.floor(n) .. " for " .. whom .. ")"
end

local function changed()
    if AuctionValueAPI and AuctionValueAPI.ShoppingChanged then AuctionValueAPI.ShoppingChanged() end
end

local function source()
    local rows, bought = {}, {}
    local fromStock = ns.State.Mine().fromStock or {}
    for _, row in ipairs(ns.State.ShoppingList(changed)) do
        bought[row.itemID] = true
        rows[#rows + 1] = { itemID = row.itemID, count = row.count, cost = row.cost,
            available = row.available, note = needText(row), fromStock = fromStock[row.itemID] }
    end
    -- Stock the queue uses with nothing to buy still has to be set aside.
    for itemID, n in pairs(fromStock) do
        if n > 0 and not bought[itemID] then rows[#rows + 1] = { itemID = itemID, count = 0, fromStock = n } end
    end
    return rows
end

ns.OnLoaded(function()
    if not (AuctionValueAPI and AuctionValueAPI.ShoppingSource) then return end
    AuctionValueAPI.ShoppingSource("Craft queue", source)
    ns.State.OnChange(changed)
    ns.OnRefresh(changed)
end)
