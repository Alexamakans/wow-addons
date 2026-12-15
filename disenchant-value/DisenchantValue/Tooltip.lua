-- Item tooltip lines: what disenchanting the item is expected to give, and the odds.
local _, ns = ...

local LABEL = { 0.8, 0.8, 0.8 }
local WHITE = { 1, 1, 1 }
local GREY = "|cffaaaaaa"

local function money(copper)
    return GetMoneyString(math.floor(copper + 0.5), true)
end

local function add(tooltip, left, right)
    tooltip:AddDoubleLine(left, right, LABEL[1], LABEL[2], LABEL[3], WHITE[1], WHITE[2], WHITE[3])
end

-- Whole percent, or one decimal under 1%.
local function percent(chance)
    local p = chance * 100
    if p < 1 then return string.format("%.1f%%", p) end
    return math.floor(p + 0.5) .. "%"
end

local function amount(o, source)
    local lo, hi = o.min, o.max
    if source == "learned" then lo, hi = math.floor(lo + 0.5), math.floor(hi + 0.5) end
    return lo == hi and tostring(lo) or (lo .. "-" .. hi)
end

local function priceOf(itemID)
    return (ns.Price.Sell(itemID, ns.settings))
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
        ns.settings.learnMin)
    local value, partial = ns.ExpectedValue(outcomes, priceOf)
    add(tooltip, "Disenchant", value and (money(value) .. (partial and "+" or "")) or "?")

    if not ns.settings.breakdown then return end
    for _, o in ipairs(outcomes) do
        local price = priceOf(o.itemID)
        add(tooltip, "  " .. percent(o.chance) .. "  " .. amount(o, source) .. " " .. (ns.ItemName(o.itemID) or "?"),
            price and money(price) or "?")
    end
    tooltip:AddLine(GREY .. (source == "learned" and ("Your " .. n .. " disenchants") or "Classic odds") .. "|r")
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, addLines)
ns.RefreshTooltipOnModifier(function() return ns.settings and ns.settings.tooltipModifier end)
