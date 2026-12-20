-- Pure logic for the auction house's Disenchant tab: which listed items are worth
-- buying to disenchant, and the live auctions of one of them.
local _, ns = ...

-- Expected copper of disenchanting one item of a bracket, whether it is partial, and the
-- least and most it can give (ns.ValueRange), with your own odds once you have enough of
-- them. priceOf(itemID) gives copper or nil.
function ns.ValueOf(bracketID, priceOf)
    local outcomes = ns.Outcomes(bracketID, DisenchantValueDB and DisenchantValueDB.learned, ns.LearnMin())
    local value, partial = ns.ExpectedValue(outcomes, priceOf)
    if not value then return nil end
    local lo, hi = ns.ValueRange(outcomes, priceOf)
    return value, partial, lo, hi
end

local function byProfit(a, b)
    if a.profit ~= b.profit then return a.profit > b.profit end
    if a.itemID ~= b.itemID then return a.itemID < b.itemID end
    return a.key < b.key
end

local function byROI(a, b)
    if a.roi ~= b.roi then return a.roi > b.roi end
    return byProfit(a, b)
end

-- Most of a field first; rows without it (nil) last; then by profit.
local function byField(field)
    return function(a, b)
        local x, y = a[field], b[field]
        if x ~= y then
            if x == nil then return false end
            if y == nil then return true end
            return x > y
        end
        return byProfit(a, b)
    end
end

local SORTS = { profit = byProfit, roi = byROI, worst = byField("worst"), best = byField("best") }

-- Rows { key, itemID, bracket, cost, value, partial, profit, roi, worst, best } for the price keys worth
-- disenchanting, most profit first; with sortBy "roi" the best return on the buyout
-- (roi = profit / cost) first, "worst" the highest worst-case profit first, "best" the
-- highest best-case profit first. costOf(key) and valueOf(bracketID) give copper or nil
-- (valueOf also whether the value is partial, and the least and most one disenchant gives,
-- which make worst and best: the least and most profit, nil when unknown). Without
-- showAll, only brackets rank can disenchant are listed.
function ns.ProfitRows(keys, costOf, valueOf, rank, showAll, sortBy)
    local rows = {}
    for _, key in ipairs(keys) do
        local itemID = tonumber(key:match("^%d+"))
        local bracket = itemID and ns.BracketOf(itemID)
        if bracket and (showAll or ns.CanDisenchant(bracket, rank)) then
            local cost = costOf(key)
            local value, partial, lo, hi = nil, nil, nil, nil
            if cost then value, partial, lo, hi = valueOf(bracket) end
            if value and value - cost > 0 then
                rows[#rows + 1] = { key = key, itemID = itemID, bracket = bracket, cost = cost,
                    value = value, partial = partial and true or false, profit = value - cost,
                    roi = cost > 0 and (value - cost) / cost or math.huge,
                    worst = lo and lo - cost, best = hi and hi - cost }
            end
        end
    end
    table.sort(rows, SORTS[sortBy] or byProfit)
    return rows
end

local function byUnitPrice(a, b)
    local ua, ub = a.buyout / a.quantity, b.buyout / b.quantity
    if ua ~= ub then return ua < ub end
    return a.auctionID < b.auctionID
end

-- The auctions of an item search (GetItemSearchResultInfo tables) that can be bought
-- out and aren't yours, cheapest per item first, each with its profit at value per item.
function ns.LiveAuctions(results, value)
    local list = {}
    for _, r in ipairs(results) do
        local quantity = r.quantity or 1
        if r.buyoutAmount and r.buyoutAmount > 0 and quantity > 0 and not r.containsOwnerItem then
            list[#list + 1] = { auctionID = r.auctionID, buyout = r.buyoutAmount, quantity = quantity,
                link = r.itemLink, timeLeft = r.timeLeft, profit = value * quantity - r.buyoutAmount }
        end
    end
    table.sort(list, byUnitPrice)
    return list
end

function ns.CheapestProfitable(list)
    for _, a in ipairs(list) do
        if a.profit > 0 then return a end
    end
end

-- The row after the one with key; nil at the end or when key isn't listed.
function ns.NextRow(rows, key)
    for i, r in ipairs(rows) do
        if r.key == key then return rows[i + 1] end
    end
end

-- After a search for rows' key: the row to move on to when nothing it found is profitable,
-- else nil. Auctions come cheapest first, so a page without a profitable one settles it;
-- an empty list only counts once the search is complete. A key no longer listed starts
-- again at the top.
function ns.AfterSearch(rows, key, auctions, complete)
    if ns.CheapestProfitable(auctions) then return nil end
    if #auctions == 0 and not complete then return nil end
    local listed = false
    for _, r in ipairs(rows) do if r.key == key then listed = true end end
    local nextRow = listed and ns.NextRow(rows, key) or (not listed and rows[1]) or nil
    if nextRow and nextRow.key ~= key then return nextRow end
end

-- What the Refresh button searches, in order: first every material the rows' brackets can
-- give (so values are fresh before costs), then every item, each once. outcomesOf(bracket)
-- gives ns.Outcomes rows. { kind = "mat" | "item", itemID, keys (items: the rows' keys) }.
function ns.RefreshQueue(rows, outcomesOf)
    local mats, items, seenMat, seenItem, brackets = {}, {}, {}, {}, {}
    for _, r in ipairs(rows) do
        if not brackets[r.bracket] then
            brackets[r.bracket] = true
            for _, o in ipairs(outcomesOf(r.bracket) or {}) do
                if not seenMat[o.itemID] then
                    seenMat[o.itemID] = true
                    mats[#mats + 1] = { kind = "mat", itemID = o.itemID }
                end
            end
        end
        local item = seenItem[r.itemID]
        if not item then
            item = { kind = "item", itemID = r.itemID, keys = {} }
            seenItem[r.itemID] = item
            items[#items + 1] = item
        end
        item.keys[#item.keys + 1] = r.key
    end
    for _, it in ipairs(items) do mats[#mats + 1] = it end
    return mats
end

local LIVE_FIELD = { curLow = "l", weekLow = "l", curMed = "m", weekMed = "m", curHigh = "h", weekHigh = "h" }

-- A refreshed material's price for a sell source field: its low, median or high right
-- now ({ l, m, h } from AuctionValueAPI.Summarize), whichever the field asks for.
function ns.LiveField(summary, field)
    local k = LIVE_FIELD[field]
    return k and summary and summary[k] or nil
end
