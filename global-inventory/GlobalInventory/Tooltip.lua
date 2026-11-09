-- Item tooltips: adds how many of the item the current group owns, with a line per
-- character. Lines come from Format.TooltipLines.
local _, ns = ...

local GREY = { 0.8, 0.8, 0.8 }
local GOLD = { 1, 0.82, 0 }

local function validTooltip(tooltip)
    return tooltip == GameTooltip or tooltip == ItemRefTooltip
        or tooltip == ShoppingTooltip1 or tooltip == ShoppingTooltip2
        or tooltip == ItemRefShoppingTooltip1 or tooltip == ItemRefShoppingTooltip2
end

-- Some getters hand over a link without the real item (recipes shown via a hyperlink,
-- merchant items), so the link is looked up again as Syndicator does.
local function displayedLink(tooltip, info)
    local _, link = TooltipUtil.GetDisplayedItem(tooltip)
    local getter = info.getterName
    if getter == "GetHyperlink" then
        local _, newLink = C_Item.GetItemInfo(info.getterArgs[1])
        link = newLink or link
    elseif getter == "GetMerchantItem" then
        link = GetMerchantItemLink(info.getterArgs[1]) or link
    end
    return link
end

local function addLines(tooltip)
    if not (ns.settings and ns.settings.tooltips and ns.store) then return end
    if tooltip:IsForbidden() or not validTooltip(tooltip) then return end
    local info = tooltip.processingInfo
    -- Some tooltips (old-style addon scans) have no processing info.
    if not info or info.excludeLines then return end

    local link = displayedLink(tooltip, info)
    local itemID = link and C_Item.GetItemInfoInstant(link)
    if not itemID then
        local _, _, displayedID = TooltipUtil.GetDisplayedItem(tooltip)
        itemID = displayedID
    end
    if not itemID then return end

    local total, entries = ns.store:Count(itemID, ns.group)
    local lines = ns.Format.TooltipLines(total, entries, ns.store, ns.guid, ns.Now())
    for i, line in ipairs(lines) do
        local right = i == 1 and GOLD or GREY
        tooltip:AddDoubleLine(line[1], line[2], GREY[1], GREY[2], GREY[3], right[1], right[2], right[3])
    end
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, addLines)
