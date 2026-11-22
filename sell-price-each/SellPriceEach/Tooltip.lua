-- Item tooltips: appends a faded "(<count> x <price of one>)" to the game's "Sell Price: <stack price>"
-- line. The game adds that line as text (GameTooltip_OnTooltipAddMoney), before item
-- post-calls run, so here it's found by its label and its text is extended.
local _, ns = ...

local function sellLinePrice(data)
    local sellType = Enum.TooltipDataLineType and Enum.TooltipDataLineType.SellPrice
    for _, line in ipairs(data and data.lines or {}) do
        if line.type == sellType then return line.price end
    end
end

local function addEach(tooltip, data)
    if not (ns.settings and ns.settings.enabled) or tooltip.isShopping then return end
    local link = ns.TooltipItemLink(tooltip, data)
    if not link then return end
    local stackPrice = sellLinePrice(data)
    local unitPrice = select(11, C_Item.GetItemInfo(link))
    if not ns.StackCount(stackPrice, unitPrice) then return end
    local name = tooltip:GetName()
    if not name then return end
    for i = 1, tooltip:NumLines() do
        local fs = _G[name .. "TextLeft" .. i]
        local text = fs and fs:GetText()
        if text and not ns.IsSecret(text) then
            local new = ns.WithEach(text, SELL_PRICE, stackPrice, unitPrice,
                function(copper) return GetMoneyString(copper, true) end)
            if new then
                fs:SetText(new)
                tooltip:Show() -- resize to the longer line
                return
            end
        end
    end
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, addEach)
