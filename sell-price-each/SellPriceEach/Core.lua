-- Settings and the line text. Shared helpers, events and settings loading are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    enabled = true,
}

-- The added price is faded grey, like AuctionTooltip's secondary prices.
ns.FADED = "|cffaaaaaa"

-- How many items a stack's sell price covers: stackPrice / unitPrice, or nil when that
-- isn't a whole stack of more than one (no price, or a price that doesn't divide evenly).
function ns.StackCount(stackPrice, unitPrice)
    if type(stackPrice) ~= "number" or type(unitPrice) ~= "number" or unitPrice <= 0 then return nil end
    local count = stackPrice / unitPrice
    if count < 2 or count ~= math.floor(count) then return nil end
    return count
end

-- The sell price line with the price of one item added, faded:
-- "Sell Price: 1s 20c" -> "Sell Price: 1s 20c |cffaaaaaa(20 x 6c)|r". Nil when it shouldn't change: not
-- a stack, not the line with the money in it (the min/max form has only the label), or
-- already done.
function ns.WithEach(text, label, stackPrice, unitPrice, formatMoney)
    if type(text) ~= "string" or type(label) ~= "string" then return nil end
    local prefix = label .. ":"
    if text:sub(1, #prefix) ~= prefix or not text:sub(#prefix + 1):find("%S") then return nil end
    if text:find(" " .. ns.FADED .. "(", 1, true) then return nil end
    local count = ns.StackCount(stackPrice, unitPrice)
    if not count then return nil end
    return text .. " " .. ns.FADED .. "(" .. count .. " x " .. formatMoney(unitPrice) .. ")|r"
end
