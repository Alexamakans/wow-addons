-- The auction house's Disenchant tab: items from AuctionValue's latest scan that are
-- worth more disenchanted than they cost, the selected item's live auctions, and a
-- button that buys the cheapest profitable one per click.
--
-- Blizzard's auction house state is never written: no SetDisplayMode, no changes to
-- AuctionHouseFrame's Tabs, numTabs or selectedTab. The tab's page is our own frame in
-- the window, built from the auction house's own textures; Blizzard's pages stay shown
-- under it at alpha 0, and the tab looks are drawn per tab button.
local _, ns = ...

local AHTab = {}
ns.AHTab = AHTab

local ROW_H, AUCTION_H = 20, 20
local SEARCH_TIMEOUT, BUY_TIMEOUT = 5, 5
local TIME_LEFT = { [0] = "Short", [1] = "Medium", [2] = "Long", [3] = "Very long" }

local tab, page, listBox, auctionBox, buyButton, showAllBox, footer, emptyText, auctionText, auctionsTitle
local refreshButton
local rows = {}         -- the profit rows shown
local neutral = false   -- the open auction house is a neutral one
local selected = nil    -- the selected row (a copy, so it outlives redraws)
local auctions = nil    -- live auctions of the selected item (ns.LiveAuctions), nil until searched
local live = {}         -- key -> cheapest live buyout per item, or false when nothing is listed
local liveScan = nil    -- LastScan the live costs belong to
local searching = nil   -- item ID being searched
local waitingKeyInfo = nil -- item ID waiting for ITEM_KEY_ITEM_INFO_RECEIVED
local pending = nil     -- auction ID bought, awaiting the outcome
local token = 0         -- bumps on every search, so stale search timers do nothing
local buyToken = 0      -- bumps on every purchase; its own, so a search can't void the buy timeout
local refresh = nil     -- the running Refresh: { queue, index, sent, waitingKey, token }

local function api() return _G.AuctionValueAPI end

local function priceOf(itemID) return ns.MatPrice(itemID) end

-- Building the rows ---------------------------------------------------------------------

local function costOf(key)
    local l = live[key]
    if l ~= nil then return l or nil end
    return api().Price(key, "curLow", neutral)
end

local function buildRows()
    local keys, n = api().CurrentKeys()
    neutral = n and true or false
    local scan = api().LastScan(neutral)
    if scan ~= liveScan then
        live, liveScan = {}, scan
        wipe(ns.liveMats) -- a new scan's prices are newer than any refresh
    end
    local values = {}
    local function valueOf(bracket)
        local v = values[bracket]
        if not v then
            v = { ns.ValueOf(bracket, priceOf) }
            values[bracket] = v
        end
        return v[1], v[2], v[3], v[4]
    end
    return ns.ProfitRows(keys or {}, costOf, valueOf, ns.EnchantingRank(), ns.settings.deShowAll,
        ns.settings.deSort)
end

-- The page ----------------------------------------------------------------------------

local search, redraw, requestRedraw, selectRow, updateRefreshButton -- defined below

local function updateBuy()
    local best = auctions and ns.CheapestProfitable(auctions)
    local ok = best and not pending and not searching and GetMoney() >= best.buyout
    buyButton:SetEnabled(ok and true or false)
    if best then
        buyButton:SetText("Buy " .. ns.MoneyText(best.buyout) .. "  " .. ns.GainText(best.profit))
    else
        buyButton:SetText("Buy cheapest")
    end
end

local function drawAuctions()
    local list = auctions or {}
    for i, a in ipairs(list) do a.index = i end
    auctionBox:SetDataProvider(CreateDataProvider(list), ScrollBoxConstants.RetainScrollPosition)
    local name = selected and (ns.ItemName(selected.itemID) or ("item " .. selected.itemID))
    auctionsTitle:SetText(name and ("Auctions of " .. name .. " right now") or "Auctions right now")
    if not selected then
        auctionText:SetText("Click an item above to see its auctions.")
    elseif searching or waitingKeyInfo then
        auctionText:SetText("Searching...")
    elseif #list == 0 then
        auctionText:SetText("No auctions you can buy out.")
    else
        auctionText:SetText("")
    end
    updateBuy()
end

function redraw()
    if not (page and page:IsShown()) then return end
    rows = buildRows()
    for i, r in ipairs(rows) do
        r.index = i
        if selected and selected.key == r.key then selected.value = r.value end
    end
    listBox:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
    local scan = api().LastScan(neutral)
    if refresh then
        local step = refresh.queue[refresh.index]
        local name = step and (ns.ItemName(step.itemID) or ("item " .. step.itemID)) or ""
        footer:SetText(("Refreshing %d of %d: %s"):format(refresh.index, #refresh.queue, name))
    elseif not scan then
        footer:SetText("No scan yet. Scan with AuctionValue's Scan button.")
    else
        footer:SetText(("%d items, scan %s"):format(#rows, ns.Ago(time() - scan, true)))
    end
    if #rows == 0 and not ns.settings.deShowAll and not ns.EnchantingRank() then
        emptyText:SetText("Your character doesn't know Enchanting. Tick Show all to list everything.")
    elseif #rows == 0 and scan then
        emptyText:SetText("Nothing listed is worth more disenchanted than it costs.")
    else
        emptyText:SetText("")
    end
    updateRefreshButton()
    drawAuctions()
end
AHTab.Redraw = redraw

-- One redraw a moment later however many ask: item names arriving and AuctionValue's data
-- changing come in bursts, and each redraw walks every scanned item.
local redrawQueued = false
function requestRedraw()
    if redrawQueued then return end
    redrawQueued = true
    C_Timer.After(0.1, function()
        redrawQueued = false
        redraw()
    end)
end

-- Live search -------------------------------------------------------------------------

local SORTS = nil
local function sorts()
    if not SORTS then
        SORTS = { { sortOrder = Enum.AuctionHouseSortOrder.Buyout, reverseSort = false } }
    end
    return SORTS
end

function search(row)
    if not (row and C_AuctionHouse) then return end
    local itemKey = C_AuctionHouse.MakeItemKey(row.itemID)
    if not C_AuctionHouse.GetItemKeyInfo(itemKey) then
        waitingKeyInfo = row.itemID -- ITEM_KEY_ITEM_INFO_RECEIVED brings us back
        drawAuctions()
        return
    end
    waitingKeyInfo = nil
    token = token + 1
    local mine = token
    searching = row.itemID
    C_AuctionHouse.SendSearchQuery(itemKey, sorts(), true)
    C_Timer.After(SEARCH_TIMEOUT, function()
        if token == mine and searching then
            searching = nil
            drawAuctions()
        end
    end)
    drawAuctions()
end

function selectRow(row)
    selected = row and { key = row.key, itemID = row.itemID, bracket = row.bracket, value = row.value } or nil
    auctions = nil
    if selected then search(selected) end
    redraw()
end

-- The results of our search for the selected item.
local function onResults(itemKey)
    if not (selected and type(itemKey) == "table" and itemKey.itemID == selected.itemID) then return end
    if not (page and page:IsShown()) then return end
    local results = {}
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(itemKey) or 0 do
        local r = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
        -- A suffixed row only takes its own suffix's auctions.
        if r and (not selected.key:find(":") or (r.itemLink and api().KeyFromLink(r.itemLink) == selected.key)) then
            results[#results + 1] = r
        end
    end
    local value = selected.value or ns.ValueOf(selected.bracket, priceOf) or 0
    auctions = ns.LiveAuctions(results, value)
    local complete = C_AuctionHouse.HasFullItemSearchResults and C_AuctionHouse.HasFullItemSearchResults(itemKey)
    if #auctions == 0 and not complete then return drawAuctions() end -- more to come
    searching = nil
    local cheapest = auctions[1]
    live[selected.key] = cheapest and math.floor(cheapest.buyout / cheapest.quantity) or false
    -- Nothing profitable left: move on to the next item, so the next click buys from it.
    local nextRow = ns.AfterSearch(rows, selected.key, auctions, complete)
    if nextRow then return selectRow(nextRow) end
    redraw()
end

-- Refresh -----------------------------------------------------------------------------
-- Searches every material the listed items can disenchant into, then every listed item,
-- one at a time: materials get their prices now (ns.liveMats), items their cheapest
-- buyout now (live). Each search waits for the throttle, its item key's info and its
-- full results, or gives up after SEARCH_TIMEOUT and moves on.

local refreshStep -- defined below

function updateRefreshButton()
    if not refreshButton then return end
    refreshButton:SetText(refresh and "Stop" or "Refresh")
    refreshButton:SetEnabled(refresh ~= nil or #rows > 0)
end

local function stopRefresh()
    refresh = nil
    updateRefreshButton()
    redraw()
end

-- Done with the current entry: on to the next one.
local function refreshNext()
    if not refresh then return end
    refresh.index = refresh.index + 1
    refresh.waitingKey = nil
    refresh.sent = nil
    if refresh.index > #refresh.queue then return stopRefresh() end
    requestRedraw()
    refreshStep()
end

function refreshStep()
    local r = refresh
    if not r or not (page and C_AuctionHouse) then return end
    local step = r.queue[r.index]
    if not C_AuctionHouse.IsThrottledMessageSystemReady() then
        -- AUCTION_HOUSE_THROTTLED_SYSTEM_READY resumes; this retry in case it never comes.
        r.token = r.token + 1
        local mine = r.token
        C_Timer.After(0.5, function()
            if refresh == r and r.token == mine and not r.sent then refreshStep() end
        end)
        return
    end
    local itemKey = C_AuctionHouse.MakeItemKey(step.itemID)
    if not C_AuctionHouse.GetItemKeyInfo(itemKey) then
        r.waitingKey = step.itemID -- ITEM_KEY_ITEM_INFO_RECEIVED resumes
    else
        r.waitingKey = nil
        r.sent = true
        C_AuctionHouse.SendSearchQuery(itemKey, sorts(), true)
    end
    r.token = r.token + 1
    local mine, index = r.token, r.index
    C_Timer.After(SEARCH_TIMEOUT, function()
        if refresh == r and r.token == mine and r.index == index then refreshNext() end
    end)
end

local function startRefresh()
    if refresh or #rows == 0 then return end
    local learned, min = DisenchantValueDB and DisenchantValueDB.learned, ns.LearnMin()
    local queue = ns.RefreshQueue(rows, function(bracket) return (ns.Outcomes(bracket, learned, min)) end)
    refresh = { queue = queue, index = 1, token = 0 }
    updateRefreshButton()
    redraw()
    refreshStep()
end

-- A material's full commodity results: its prices now. Nothing listed keeps the scan's.
local function refreshMat(itemID)
    local r = refresh
    local step = r and r.sent and r.queue[r.index]
    if not (step and step.kind == "mat" and step.itemID == itemID) then return end
    if not C_AuctionHouse.HasFullCommoditySearchResults(itemID) then return end
    local levels = {}
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0 do
        local a = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
        if a and a.unitPrice and a.unitPrice > 0 and a.quantity and a.quantity > 0 then
            levels[#levels + 1] = { unit = a.unitPrice, qty = a.quantity }
        end
    end
    local summary = #levels > 0 and api().Summarize and api().Summarize(levels)
    if summary then ns.liveMats[itemID] = summary end
    refreshNext()
end

-- An item's full results: each of its rows' cheapest buyout per item now (a suffixed row
-- only its own suffix's), or false when none can be bought. A material that turns out not
-- to be a commodity is priced from these results too.
local function refreshItem(itemKey)
    local r = refresh
    local step = r and r.sent and r.queue[r.index]
    if not (step and type(itemKey) == "table" and itemKey.itemID == step.itemID) then return end
    if not C_AuctionHouse.HasFullItemSearchResults(itemKey) then return end
    local results = {}
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(itemKey) or 0 do
        results[#results + 1] = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
    end
    if step.kind == "mat" then
        local levels = {}
        for _, a in ipairs(results) do
            if a.buyoutAmount and a.buyoutAmount > 0 and a.quantity and a.quantity > 0 then
                levels[#levels + 1] = { unit = a.buyoutAmount / a.quantity, qty = a.quantity }
            end
        end
        local summary = #levels > 0 and api().Summarize and api().Summarize(levels)
        if summary then ns.liveMats[step.itemID] = summary end
        return refreshNext()
    end
    for _, key in ipairs(step.keys) do
        local mine = {}
        for _, a in ipairs(results) do
            if not key:find(":") or (a.itemLink and api().KeyFromLink(a.itemLink) == key) then
                mine[#mine + 1] = a
            end
        end
        local cheapest = ns.LiveAuctions(mine, 0)[1]
        live[key] = cheapest and math.floor(cheapest.buyout / cheapest.quantity) or false
    end
    refreshNext()
end

-- Buying ------------------------------------------------------------------------------

local function purchaseDone()
    if not pending then return end
    pending = nil
    if selected then search(selected) else updateBuy() end
end

local function buy()
    local best = auctions and ns.CheapestProfitable(auctions)
    if not best or pending or searching or GetMoney() < best.buyout then return end
    buyToken = buyToken + 1
    local mine = buyToken
    pending = best.auctionID
    C_AuctionHouse.PlaceBid(best.auctionID, best.buyout)
    updateBuy()
    C_Timer.After(BUY_TIMEOUT, function()
        if buyToken == mine and pending then purchaseDone() end
    end)
end

-- Rows --------------------------------------------------------------------------------
-- Styled like Blizzard's auction lists (Blizzard_AuctionHouseItemList.xml): alternating
-- row stripes, its highlight and selection atlases, the small item icon border.

-- Columns, from the right edge of a list. The item name takes what is left.
local LIST_COLUMNS = {
    { key = "roi", label = "ROI", width = 60, sort = "roi",
      explain = "Best return on what you pay first: profit as a share of the cheapest buyout." },
    { key = "best", label = "Best", width = 95, sort = "best",
      explain = "Highest best-case profit first: what the richest disenchant would make." },
    { key = "worst", label = "Worst", width = 95, sort = "worst",
      explain = "Highest worst-case profit first: the safest buys, what even the poorest disenchant makes." },
    { key = "profit", label = "Profit", width = 105, sort = "profit", explain = "Most profit first." },
    { key = "value", label = "Disenchant value", width = 115 },
    { key = "cost", label = "Cheapest buyout", width = 115 },
}
local AUCTION_COLUMNS = {
    { key = "profit", label = "Profit", width = 120 },
    { key = "timeLeft", label = "Time left", width = 90 },
    { key = "price", label = "Buyout", width = 150 },
}

-- Where each column's right edge sits, counted from the list's right edge.
local function placeColumns(columns)
    local right = 0
    for _, c in ipairs(columns) do
        c.right = right
        right = right + c.width
    end
    return right
end
local LIST_RIGHT, AUCTION_RIGHT = placeColumns(LIST_COLUMNS), placeColumns(AUCTION_COLUMNS)

local function stripe(row, index)
    row.stripe:SetAtlas(index % 2 == 0 and "auctionhouse-rowstripe-1" or "auctionhouse-rowstripe-2")
end

-- The parts every row has: stripe, highlight, cells (right aligned in their columns),
-- the name filling the rest, and a tooltip.
local function rowBase(row, columns, nameLeft, nameRight, tooltip)
    row.stripe = row:CreateTexture(nil, "BACKGROUND")
    row.stripe:SetAllPoints()
    row:SetHighlightAtlas("auctionhouse-ui-row-highlight", "ADD")
    for _, c in ipairs(columns) do
        local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("RIGHT", -(c.right + 6), 0)
        fs:SetWidth(c.width - 12)
        fs:SetJustifyH("RIGHT")
        fs:SetWordWrap(false)
        row[c.key] = fs
    end
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("LEFT", nameLeft, 0)
    row.name:SetPoint("RIGHT", -(nameRight + 6), 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row:SetScript("OnEnter", function(self)
        if not self.data then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if tooltip(self.data) then GameTooltip:Show() else GameTooltip:Hide() end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- "+45%" in the gain colour; "" when the buyout is free.
local function roiText(roi)
    if not roi or roi == math.huge then return "" end
    return "|cff40ff40+" .. math.floor(roi * 100 + 0.5) .. "%|r"
end

local function initRow(row, data)
    if not row.name then
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(ROW_H - 4, ROW_H - 4)
        row.icon:SetPoint("LEFT", 4, 0)
        row.iconBorder = row:CreateTexture(nil, "OVERLAY")
        row.iconBorder:SetAtlas("auctionhouse-itemicon-small-border")
        row.iconBorder:SetPoint("TOPLEFT", row.icon, -1, 1)
        row.iconBorder:SetPoint("BOTTOMRIGHT", row.icon, 1, -1)
        rowBase(row, LIST_COLUMNS, ROW_H + 6, LIST_RIGHT, function(d)
            GameTooltip:SetItemByID(d.itemID)
            return true
        end)
        row.selectedTex = row:CreateTexture(nil, "OVERLAY")
        row.selectedTex:SetAllPoints()
        row.selectedTex:SetAtlas("auctionhouse-ui-row-select")
        row.selectedTex:SetBlendMode("ADD")
        row:SetScript("OnClick", function(self) if self.data then selectRow(self.data) end end)
    end
    row.data = data
    stripe(row, data.index)
    row.icon:SetTexture(C_Item.GetItemIconByID and C_Item.GetItemIconByID(data.itemID))
    local name = ns.ItemName(data.itemID, requestRedraw) or ("item " .. data.itemID)
    row.name:SetText(name)
    local quality = ns.DE_BRACKETS[data.bracket] and ns.DE_BRACKETS[data.bracket].quality
    local color = quality and ITEM_QUALITY_COLORS[quality]
    if color then row.name:SetTextColor(color.r, color.g, color.b) else row.name:SetTextColor(1, 1, 1) end
    row.cost:SetText(ns.MoneyText(data.cost))
    row.value:SetText(ns.MoneyText(data.value) .. (data.partial and "+" or ""))
    row.profit:SetText(ns.GainText(data.profit))
    row.worst:SetText(ns.GainText(data.worst, true))
    row.best:SetText(ns.GainText(data.best, true) .. (data.partial and "+" or ""))
    row.roi:SetText(roiText(data.roi))
    row.selectedTex:SetShown(selected ~= nil and selected.key == data.key)
end

local function initAuction(row, data)
    if not row.price then
        rowBase(row, AUCTION_COLUMNS, 8, AUCTION_RIGHT, function(d)
            if not d.link then return false end
            GameTooltip:SetHyperlink(d.link)
            return true
        end)
    end
    row.data = data
    stripe(row, data.index)
    local price = ns.MoneyText(data.buyout)
    if data.quantity > 1 then price = price .. "  (" .. data.quantity .. ")" end
    row.price:SetText(price)
    row.name:SetText(data.link or "")
    row.timeLeft:SetText(TIME_LEFT[data.timeLeft] or "")
    row.profit:SetText(ns.GainText(data.profit))
    local alpha = data.profit > 0 and 1 or 0.45
    row.price:SetAlpha(alpha); row.name:SetAlpha(alpha); row.timeLeft:SetAlpha(alpha); row.profit:SetAlpha(alpha)
end

-- Tab and page ------------------------------------------------------------------------

local BLIZZARD_TABS = { "BuyTab", "SellTab", "AuctionsTab" }
local TITLE = "Disenchant"

-- A list like Blizzard's (AuctionHouseItemListTemplate): an inset with an auction house
-- background, a row of column headers, the scrolling rows below them.
local function listArea(parent, atlas, columns, rightWidth, firstLabel, init)
    local area = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    local bg = area:CreateTexture(nil, "BACKGROUND", nil, 1)
    bg:SetAtlas(atlas)
    bg:SetPoint("TOPLEFT", 3, -22)
    bg:SetPoint("BOTTOMRIGHT", -3, 3)
    local header = CreateFrame("Frame", nil, area)
    header:SetPoint("TOPLEFT", 4, -1)
    header:SetPoint("TOPRIGHT", -26, -1)
    header:SetHeight(19)
    area.headers = {}
    local function column(label, width)
        local b = CreateFrame("Button", nil, header, "ColumnDisplayButtonShortTemplate")
        b:SetText(label)
        b:SetHeight(19)
        if width then b:SetWidth(width + 2) end -- Blizzard's headers overlap by 2
        b:SetEnabled(false)
        return b
    end
    local first = column(firstLabel)
    first:SetPoint("TOPLEFT")
    first:SetPoint("TOPRIGHT", -rightWidth + 2, 0)
    for _, c in ipairs(columns) do
        local b = column(c.label, c.width)
        b:SetPoint("TOPRIGHT", -c.right, 0)
        area.headers[c.key] = b
    end
    local box = ns.ScrollList(area, { extent = columns == LIST_COLUMNS and ROW_H or AUCTION_H, init = init,
        left = 4, top = 26, right = 26, bottom = 3, gap = 9 })
    return area, box
end

-- The Profit, ROI, Worst and Best headings: click one to sort by it. The sorted one has the arrow.
local function updateSortHeadings()
    for _, c in ipairs(LIST_COLUMNS) do
        local b = c.sort and c.button
        if b then b.Arrow:SetShown((ns.settings.deSort or "profit") == c.sort) end
    end
end

local function sortable(b, c)
    c.button = b
    b:SetEnabled(true)
    b.Arrow = b:CreateTexture(nil, "OVERLAY")
    b.Arrow:SetAtlas("auctionhouse-ui-sortarrow", true)
    b.Arrow:SetPoint("LEFT", b.Text, "RIGHT", 3, 0)
    b.Arrow:SetTexCoord(0, 1, 0, 1)
    b:SetScript("OnClick", function()
        ns.settings.deSort = c.sort
        updateSortHeadings()
        redraw()
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Sort by " .. c.label)
        GameTooltip:AddLine(c.explain, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Blizzard's own pages stay shown underneath (hiding them would run their OnHide scripts
-- as our addon); they are only made invisible, which runs no Blizzard code.
local faded = {}  -- frame -> its alpha before
local savedTitle = nil

local function titleText()
    local c = AuctionHouseFrame.TitleContainer
    return c and c.TitleText
end

local function onPageShow()
    for _, mode in pairs(AuctionHouseFrameDisplayMode or {}) do
        if type(mode) == "table" then
            for _, key in ipairs(mode) do
                local f = type(key) == "string" and AuctionHouseFrame[key]
                if type(f) == "table" and f.SetAlpha and faded[f] == nil then
                    faded[f] = f:GetAlpha()
                    f:SetAlpha(0)
                end
            end
        end
    end
    local t = titleText()
    if t then
        savedTitle = t:GetText()
        t:SetText(TITLE)
    end
end

local function onPageHide()
    for f, alpha in pairs(faded) do f:SetAlpha(alpha) end
    wipe(faded)
    local t = titleText()
    -- Blizzard sets its own title when its tab changes; only undo ours.
    if t and savedTitle and t:GetText() == TITLE then t:SetText(savedTitle) end
    savedTitle = nil
end

local function showPage()
    page:Show()
    PanelTemplates_SelectTab(tab)
    for _, k in ipairs(BLIZZARD_TABS) do
        local t = AuctionHouseFrame[k]
        if t then PanelTemplates_DeselectTab(t) end
    end
    redraw()
end

local function hidePage()
    if not page:IsShown() then return end
    page:Hide()
    PanelTemplates_DeselectTab(tab)
    -- Redraw Blizzard's tabs from its own selectedTab, which we never change.
    PanelTemplates_UpdateTabs(AuctionHouseFrame)
end

local function build()
    if tab or not AuctionHouseFrame or not AuctionHouseFrame.AuctionsTab then return end
    local a = api()
    if not (a and a.CurrentKeys) then return end

    -- The page has no background of its own: the auction house window's shows through.
    page = CreateFrame("Frame", "DisenchantValueAHPage", AuctionHouseFrame)
    page:SetPoint("TOPLEFT", 2, -24)
    page:SetPoint("BOTTOMRIGHT", -2, 2)
    -- Above Blizzard's invisible pages, so they get no clicks: the Buy page's favourite
    -- stars are strata HIGH, the Sell page's item slot and Post button frame level 350.
    -- Blizzard's dialogs are strata DIALOG.
    page:SetFrameStrata("HIGH")
    page:SetFrameLevel((tonumber(AuctionHouseFrame:GetFrameLevel()) or 1) + 500)
    page:EnableMouse(true)
    page:Hide()

    -- Bottom row, beside Blizzard's money frame: Show all, the footer, Buy.
    buyButton = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    buyButton:SetSize(240, 22)
    buyButton:SetPoint("BOTTOMRIGHT", -1, 1)
    buyButton:SetScript("OnClick", buy)
    buyButton:SetMotionScriptsWhileDisabled(true)
    buyButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Buy cheapest")
        GameTooltip:AddLine("Buys the cheapest auction of this item that makes a profit, one per click. When none is left it moves on to the next item. Purchases arrive by mail.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    buyButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

    refreshButton = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    refreshButton:SetSize(90, 22)
    refreshButton:SetPoint("RIGHT", buyButton, "LEFT", -4, 0)
    refreshButton:SetMotionScriptsWhileDisabled(true)
    refreshButton:SetScript("OnClick", function()
        if refresh then stopRefresh() else startRefresh() end
    end)
    refreshButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Refresh")
        GameTooltip:AddLine("Searches the auction house for every listed item and every material they disenchant into, one at a time, so costs, values and profits are from right now instead of your last scan. Click again to stop.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    refreshButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

    showAllBox = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    showAllBox:SetSize(24, 24)
    showAllBox:SetPoint("BOTTOMLEFT", 172, 0) -- right of the money frame
    showAllBox.label = showAllBox:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    showAllBox.label:SetText("Show all")
    showAllBox.label:SetPoint("LEFT", showAllBox, "RIGHT", 2, 0)
    showAllBox:SetHitRectInsets(0, -((tonumber(showAllBox.label:GetStringWidth()) or 50) + 4), 0, 0)
    showAllBox:SetScript("OnClick", function(self)
        ns.settings.deShowAll = self:GetChecked() and true or false
        redraw()
    end)
    showAllBox:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Show all")
        GameTooltip:AddLine("Also list items your Enchanting skill is too low for (unticked: only what this character can disenchant).", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    showAllBox:SetScript("OnLeave", function() GameTooltip:Hide() end)

    footer = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    footer:SetPoint("LEFT", showAllBox, "RIGHT", 70, 0)
    footer:SetPoint("RIGHT", refreshButton, "LEFT", -8, 0)
    footer:SetJustifyH("LEFT")

    -- Live auctions, above the bottom row.
    local auctionArea
    auctionArea, auctionBox = listArea(page, "auctionhouse-background-auctions", AUCTION_COLUMNS,
        AUCTION_RIGHT, "Item", initAuction)
    auctionArea:SetPoint("BOTTOMLEFT", 3, 26)
    auctionArea:SetPoint("BOTTOMRIGHT", -3, 26)
    auctionArea:SetHeight(160)
    auctionText = auctionArea:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    auctionText:SetPoint("CENTER", 0, -10)
    auctionsTitle = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    auctionsTitle:SetPoint("BOTTOMLEFT", auctionArea, "TOPLEFT", 6, 4)
    auctionsTitle:SetPoint("BOTTOMRIGHT", auctionArea, "TOPRIGHT", -6, 4)
    auctionsTitle:SetJustifyH("LEFT")
    auctionsTitle:SetWordWrap(false)

    -- The profit list, filling the rest. Its intro sits right of the window's portrait.
    local intro = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    intro:SetPoint("TOPLEFT", 60, -8)
    intro:SetPoint("TOPRIGHT", -10, -8)
    intro:SetJustifyH("LEFT")
    intro:SetText("Items on the auction house that are worth more disenchanted than their cheapest buyout, from your last scan. Click one to see its auctions now.")
    local list
    list, listBox = listArea(page, "auctionhouse-background-index", LIST_COLUMNS, LIST_RIGHT, "Item", initRow)
    list:SetPoint("TOPLEFT", 3, -36)
    list:SetPoint("TOPRIGHT", -3, -36)
    list:SetPoint("BOTTOM", auctionArea, "TOP", 0, 22)
    for _, c in ipairs(LIST_COLUMNS) do
        if c.sort then sortable(list.headers[c.key], c) end
    end
    updateSortHeadings()
    emptyText = list:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("CENTER", 0, -10)
    emptyText:SetWidth(500)

    page:SetScript("OnShow", onPageShow)
    page:SetScript("OnHide", onPageHide)

    -- The tab template adds every tab to its parent's Tabs (parentArray), so the tab's
    -- parent is a frame of ours: AuctionHouseFrame.Tabs must stay Blizzard's own.
    local holder = CreateFrame("Frame", nil, AuctionHouseFrame)
    holder:SetAllPoints()
    tab = CreateFrame("Button", "DisenchantValueAHTab", holder, "AuctionHouseFrameTabTemplate")
    tab:SetText(TITLE)
    -- Spaced like Blizzard's own tabs: the gap between Sell and Auctions, measured once
    -- they are laid out (3 in game on 2026-12-19, though the XML says -15).
    local function place()
        local sell, auctions = AuctionHouseFrame.SellTab, AuctionHouseFrame.AuctionsTab
        local right, left = sell and tonumber(sell:GetRight()), tonumber(auctions:GetLeft())
        tab:ClearAllPoints()
        tab:SetPoint("LEFT", auctions, "RIGHT", (right and left) and (left - right) or 3, 0)
    end
    place()
    tab:HookScript("OnShow", function() C_Timer.After(0, place) end)
    PanelTemplates_TabResize(tab, 20, nil, 70)
    PanelTemplates_DeselectTab(tab)
    tab:SetScript("OnClick", function()
        PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
        showAllBox:SetChecked(ns.settings.deShowAll)
        showPage()
    end)

    for _, k in ipairs(BLIZZARD_TABS) do
        local t = AuctionHouseFrame[k]
        if t then t:HookScript("OnClick", hidePage) end
    end
    hooksecurefunc(AuctionHouseFrame, "SetDisplayMode", hidePage)
    a.OnChange(requestRedraw)
end

ns.On("ADDON_LOADED", function(name)
    if name == "Blizzard_AuctionHouseUI" then build() end
end)
ns.OnLoaded(build) -- the auction house UI may have loaded first

ns.On("AUCTION_HOUSE_SHOW", build)
ns.On("AUCTION_HOUSE_CLOSED", function()
    if page then page:Hide() end
    if tab then PanelTemplates_DeselectTab(tab) end
    selected, auctions, searching, waitingKeyInfo, pending, refresh = nil, nil, nil, nil, nil, nil
    token = token + 1
    buyToken = buyToken + 1
end)
ns.On("ITEM_SEARCH_RESULTS_UPDATED", onResults)
ns.On("ITEM_SEARCH_RESULTS_ADDED", onResults)
ns.On("ITEM_SEARCH_RESULTS_UPDATED", refreshItem)
ns.On("ITEM_SEARCH_RESULTS_ADDED", refreshItem)
ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", refreshMat)
ns.On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
    if refresh and not refresh.sent and not refresh.waitingKey then refreshStep() end
end)
ns.On("ITEM_KEY_ITEM_INFO_RECEIVED", function(itemID)
    if refresh and refresh.waitingKey == itemID then refreshStep() end
    if waitingKeyInfo and waitingKeyInfo == itemID and selected and selected.itemID == itemID then
        search(selected)
    end
end)
ns.On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(auctionID)
    if pending and (auctionID == nil or auctionID == pending) then purchaseDone() end
end)
ns.On("AUCTION_HOUSE_SHOW_ERROR", purchaseDone)
ns.On("SKILL_LINES_CHANGED", function() redraw() end)
ns.On("PLAYER_MONEY", function() if page and page:IsShown() then updateBuy() end end)
