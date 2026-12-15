-- Item tooltip price lines from AuctionValueAPI: the current AH low/median/high and the
-- 7-day averages, the same for the neutral auction house when it has data, and one value line: per item, and for a stack in your bags or bank the
-- stack's value too.
local _, ns = ...

local LABEL = { 0.8, 0.8, 0.8 }
local WHITE = { 1, 1, 1 }
local GREY = "|cffaaaaaa"

-- Stack sizes per bag slot, read when the bags change, so the tooltip post-call never asks
-- the client about the item. With C_Container.GetContainerItemInfo in the post-call, bag
-- tooltips flashed "Retrieving item information" (the game kept rebuilding them).
local counts = {} -- counts[bag][slot] = stack size
local dirty = {}

local function readBag(bag)
    local slots = {}
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
        local item = C_Container.GetContainerItemInfo(bag, slot)
        if item then slots[slot] = item.stackCount end
    end
    counts[bag] = slots
end

ns.On("PLAYER_ENTERING_WORLD", function()
    for bag = 0, NUM_BAG_SLOTS or 4 do readBag(bag) end
    local reagent = Enum.BagIndex and Enum.BagIndex.ReagentBag
    if reagent then readBag(reagent) end
end)
-- Bank tabs can only be read while the bank is open; changes after that come as BAG_UPDATE.
ns.On("BANKFRAME_OPENED", function()
    local tabs = C_Bank and C_Bank.FetchPurchasedBankTabIDs and C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character)
    for _, bag in ipairs(tabs or {}) do readBag(bag) end
end)
ns.On("BAG_UPDATE", function(bag) dirty[bag] = true end)
ns.On("BAG_UPDATE_DELAYED", function()
    for bag in pairs(dirty) do readBag(bag) end
    dirty = {}
end)

-- Only bag and bank slots give a reliable count; other tooltips return nil.
local function stackCount(info)
    if not info or info.getterName ~= "GetBagItem" or not info.getterArgs then return nil end
    local bag, slot = info.getterArgs[1], info.getterArgs[2]
    return bag and slot and counts[bag] and counts[bag][slot]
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

local function add(tooltip, left, right)
    tooltip:AddDoubleLine(left, right, LABEL[1], LABEL[2], LABEL[3], WHITE[1], WHITE[2], WHITE[3])
end

-- "<label> now" and "<label> 7d" for one auction house; neutral asks for the neutral one.
local function addMarket(tooltip, api, label, neutral, cur, week, now)
    if cur == "none" then
        local scanned = api.LastScan(neutral)
        add(tooltip, label .. " now", "none listed" .. (scanned and (GREY .. "  (" .. age(now, scanned) .. ")|r") or ""))
    elseif cur then
        add(tooltip, label .. " now", triple(cur.l, cur.m, cur.h)
            .. GREY .. "  (" .. age(now, cur.t) .. ", " .. (cur.q or "?") .. ")|r")
    end
    if week then
        add(tooltip, label .. " 7d", triple(week.l, week.m, week.h) .. GREY .. "  (" .. week.n .. "d)|r")
    end
end

local function addLines(tooltip)
    local api = AuctionValueAPI
    if not (api and ns.settings and ns.settings.tooltips) then return end
    local link = ns.TooltipItemLink(tooltip)
    if not link then return end
    local key = api.KeyFromLink(link)
    if not key then return end

    local now = time()
    local cur, week = api.Current(key), api.Week(key)
    local nCur, nWeek = api.Current(key, true), api.Week(key, true)
    if not cur and not week and not nCur and not nWeek then return end
    if not ns.ModifierHeld(ns.settings.tooltipModifier) then
        return ns.AddModifierHint(tooltip, ns.settings.tooltipModifier)
    end

    addMarket(tooltip, api, "AH", false, cur, week, now)
    addMarket(tooltip, api, "Neutral", true, nCur, nWeek, now)

    -- Value of one item under the shared sell options: "1s 45c", or for a stack
    -- "Value ×20   29s (1s 45c each)". "(vendor)" when a merchant's price is used.
    local value, from = ns.Price.Sell(key, ns.settings)
    if value then
        local tag = from == "vendor" and (GREY .. "  (vendor)|r") or ""
        local count = stackCount(tooltip.processingInfo)
        if count and count > 1 then
            add(tooltip, "Value \195\151" .. count,
                money(value * count) .. GREY .. "  (" .. money(value) .. " each)|r" .. tag)
        else
            add(tooltip, "Value", money(value) .. tag)
        end
    end
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, addLines)
ns.RefreshTooltipOnModifier(function() return ns.settings and ns.settings.tooltipModifier end)
