-- Item tooltip lines: what disenchanting the item is expected to give, and the odds.
local _, ns = ...

local LABEL = { 0.8, 0.8, 0.8 }
local WHITE = { 1, 1, 1 }
local GREY = "|cffaaaaaa"
local PROFIT = { 0.25, 1, 0.25, "|cff40ff40" }
local LOSS = { 1, 0.25, 0.25, "|cffff4040" }

local function money(copper)
    return GetMoneyString(math.floor(copper + 0.5), true)
end

local function add(tooltip, left, right, color)
    color = color or LABEL
    tooltip:AddDoubleLine(left, right, color[1], color[2], color[3], WHITE[1], WHITE[2], WHITE[3])
end

-- Whole percent, or one decimal under 1%.
local function percent(chance)
    local p = chance * 100
    if p < 1 then return string.format("%.1f%%", p) end
    return math.floor(p + 0.5) .. "%"
end

local function amount(o, source)
    local lo, hi = o.min, o.max
    return lo == hi and tostring(lo) or (lo .. "-" .. hi)
end

local function priceOf(itemID)
    return (ns.Price.Sell(itemID, ns.settings))
end

-- What one of the item is worth under the "Compare with" option, or nil.
local function itemPrice(link, itemID)
    local compare = ns.settings.compareWith
    if compare == "vendor" then return ns.Price.VendorSell(itemID) end
    if compare ~= "value" then return nil end
    local key = itemID
    local api = AuctionValueAPI
    if api and type(api.KeyFromLink) == "function" then
        local ok, k = pcall(api.KeyFromLink, link)
        if ok and k then key = k end
    end
    return (ns.Price.Sell(key, ns.settings))
end

-- " (+8g 55s)" coloured, and the label colour, for a difference; "" without one.
local function difference(diff, partial)
    if not diff then return "", nil end
    local plus = partial and "+" or ""
    if diff == 0 then return "  (even" .. plus .. ")", nil end
    local c = diff > 0 and PROFIT or LOSS
    return "  " .. c[4] .. "(" .. (diff > 0 and "+" or "-") .. money(math.abs(diff)) .. plus .. ")|r", c
end

local function addLines(tooltip)
    if not (ns.settings and ns.settings.tooltips) then return end
    local link = ns.TooltipItemLink(tooltip)
    if not link then return end
    local itemID = C_Item.GetItemInfoInstant(link)
    local bracket = itemID and ns.BracketOf(itemID)
    if not bracket then return end
    if not ns.ModifierHeld(ns.settings.tooltipModifier) then
        return ns.AddModifierHint(tooltip, ns.settings.tooltipModifier)
    end

    local outcomes, source, n = ns.Outcomes(bracket, DisenchantValueDB and DisenchantValueDB.learned,
        ns.LearnMin())
    local value, partial = ns.ExpectedValue(outcomes, priceOf)
    local diff = ns.Compare(value, itemPrice(link, itemID))
    local diffText, color = difference(diff, partial)
    add(tooltip, "Disenchant", value and (money(value) .. (partial and "+" or "") .. diffText) or "?", color)

    if not ns.settings.breakdown then return end
    for _, o in ipairs(outcomes) do
        local price = priceOf(o.itemID)
        add(tooltip, "  " .. percent(o.chance) .. "  " .. amount(o, source) .. " " .. (ns.ItemName(o.itemID) or "?"),
            price and money(price) or "?")
    end
    local vs = diff and (ns.settings.compareWith == "vendor" and ", vs. vendor" or ", vs. Value") or ""
    tooltip:AddLine(GREY .. (source == "learned" and ("Your " .. n .. " disenchants") or "Classic odds") .. vs .. "|r")
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, addLines)
ns.RefreshTooltipOnModifier(function() return ns.settings and ns.settings.tooltipModifier end)
