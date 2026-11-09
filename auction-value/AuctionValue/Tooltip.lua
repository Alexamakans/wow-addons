-- Item tooltip price lines and the sell-or-vendor verdict: the current AH low/median/
-- high, the 7-day averages, the verdict and, for stacks in bags, the stack's value.
-- The tooltip glue mirrors GlobalInventory/Tooltip.lua; it is a few lines, so it is
-- duplicated rather than shared.
local _, ns = ...

local LABEL = { 0.8, 0.8, 0.8 }
local WHITE = { 1, 1, 1 }
local GREEN = { 0.2, 1, 0.2 }
local ORANGE = { 1, 0.6, 0.1 }
local GREY = "|cffaaaaaa"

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

-- Only bag slots give a reliable count; other tooltips return nil.
local function stackCount(info)
    if info.getterName ~= "GetBagItem" or not info.getterArgs then return nil end
    local bag, slot = info.getterArgs[1], info.getterArgs[2]
    local item = bag and slot and C_Container.GetContainerItemInfo(bag, slot)
    return item and item.stackCount
end

local function money(copper)
    return GetMoneyString(math.floor(copper + 0.5), true)
end

local function moneyOrUnknown(copper)
    return copper and money(copper) or "?"
end

local function age(now, t)
    local s = math.max(0, now - t)
    if s < 3600 then return "<1h" end
    if s < 86400 then return math.floor(s / 3600) .. "h" end
    return math.floor(s / 86400) .. "d"
end

local function triple(l, m, h)
    return moneyOrUnknown(l) .. " / " .. moneyOrUnknown(m) .. " / " .. moneyOrUnknown(h)
end

local function add(tooltip, left, right, color)
    color = color or WHITE
    tooltip:AddDoubleLine(left, right, LABEL[1], LABEL[2], LABEL[3], color[1], color[2], color[3])
end

local function addLines(tooltip)
    if not (ns.settings and ns.settings.tooltips and ns.db) then return end
    if tooltip:IsForbidden() or not validTooltip(tooltip) then return end
    local info = tooltip.processingInfo
    -- Some tooltips (old-style addon scans) have no processing info.
    if not info or info.excludeLines then return end

    local link = displayedLink(tooltip, info)
    local key = ns.Key.FromLink(link)
    local group = ns.Group()
    if not (key and group) then return end

    local now = ns.Now()
    local cur = ns.db:Current(group, key)
    local week = ns.db:Week(group, key, now)
    if not cur and not week then return end

    if cur == "none" then
        local g = ns.db.data.groups[group]
        local scanned = g and g.lastScan
        add(tooltip, "AH now", "none listed" .. (scanned and (GREY .. "  (" .. age(now, scanned) .. ")|r") or ""))
    elseif cur then
        add(tooltip, "AH now", triple(cur.l, cur.m, cur.h)
            .. GREY .. "  (" .. age(now, cur.t) .. ", " .. (cur.q or "?") .. ")|r")
    end
    if week then
        add(tooltip, "AH 7d", triple(week.l, week.m, week.h) .. GREY .. "  (" .. week.n .. "d)|r")
    end

    if ns.settings.verdict then
        -- Nil before the item is cached, which gives "ahonly".
        local sell = link and select(11, C_Item.GetItemInfo(link))
        local verdict, diff = ns.Price.Verdict(ns.db, group, key, sell, now)
        if verdict == "ah" then
            add(tooltip, "", "Sell on AH (+" .. money(diff) .. " each)", GREEN)
        elseif verdict == "vendor" then
            add(tooltip, "", "Vendor it (AH \226\136\146" .. money(diff) .. " each)", ORANGE)
        elseif verdict == "ahonly" then
            add(tooltip, "", "AH only (no vendor price)", { 0.67, 0.67, 0.67 })
        end
    end

    local count = stackCount(info)
    if count and count > 1 then
        local med = ns.Price.Source(ns.db, group, key, "weekMed", now)
            or ns.Price.Source(ns.db, group, key, "curMed", now)
        if med then add(tooltip, "AH stack \195\151" .. count, money(med * count)) end
    end
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, addLines)
