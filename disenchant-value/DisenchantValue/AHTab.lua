-- The auction house's Disenchant tab: items from AuctionValue's latest scan that are
-- worth more disenchanted than they cost, the selected item's live auctions, and a
-- button that buys the cheapest profitable one per click.
--
-- Blizzard's auction house state is never written: no SetDisplayMode, no changes to
-- AuctionHouseFrame's Tabs, numTabs or selectedTab. The tab's page is our own frame
-- laid over Blizzard's, and the tab looks are drawn per tab button.
local _, ns = ...

local AHTab = {}
ns.AHTab = AHTab

local ROW_H, AUCTION_H = 22, 20
local SEARCH_TIMEOUT, BUY_TIMEOUT = 5, 5
local TIME_LEFT = { [0] = "Short", [1] = "Medium", [2] = "Long", [3] = "Very long" }

local tab, page, listBox, auctionBox, buyButton, showAllBox, footer, emptyText, auctionText, auctionsTitle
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

local function api() return _G.AuctionValueAPI end

local function priceOf(itemID) return (ns.Price.Sell(itemID, ns.settings)) end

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
    if scan ~= liveScan then live, liveScan = {}, scan end
    local values = {}
    local function valueOf(bracket)
        local v = values[bracket]
        if not v then
            local value, partial = ns.ValueOf(bracket, priceOf)
            v = { value, partial }
            values[bracket] = v
        end
        return v[1], v[2]
    end
    return ns.ProfitRows(keys or {}, costOf, valueOf, ns.EnchantingRank(), ns.settings.deShowAll,
        ns.settings.deSort)
end

-- The page ----------------------------------------------------------------------------

local search, redraw, requestRedraw, sortHeading -- defined below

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
    listBox:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
    local scan = api().LastScan(neutral)
    if not scan then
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

local function selectRow(row)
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

local function text(row, key, font, point, x, width, justify)
    local fs = row:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint(point, x, 0)
    if width then fs:SetWidth(width) end
    fs:SetJustifyH(justify or "RIGHT")
    fs:SetWordWrap(false)
    row[key] = fs
    return fs
end

local ROI_W = 50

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
        text(row, "roi", "GameFontHighlightSmall", "RIGHT", -4, ROI_W)
        text(row, "profit", "GameFontHighlightSmall", "RIGHT", -4 - ROI_W - 6, 110)
        text(row, "value", "GameFontHighlightSmall", "RIGHT", -120 - ROI_W - 6, 110)
        text(row, "cost", "GameFontHighlightSmall", "RIGHT", -236 - ROI_W - 6, 110)
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.name:SetPoint("RIGHT", row.cost, "LEFT", -6, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.selectedTex = row:CreateTexture(nil, "BACKGROUND")
        row.selectedTex:SetAllPoints()
        row.selectedTex:SetColorTexture(1, 0.82, 0, 0.15)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row:SetScript("OnEnter", function(self)
            if not self.data then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(self.data.itemID)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:SetScript("OnClick", function(self) if self.data then selectRow(self.data) end end)
    end
    row.data = data
    row.icon:SetTexture(C_Item.GetItemIconByID and C_Item.GetItemIconByID(data.itemID))
    local name = ns.ItemName(data.itemID, requestRedraw) or ("item " .. data.itemID)
    row.name:SetText(name)
    local quality = ns.DE_BRACKETS[data.bracket] and ns.DE_BRACKETS[data.bracket].quality
    local color = quality and ITEM_QUALITY_COLORS[quality]
    if color then row.name:SetTextColor(color.r, color.g, color.b) else row.name:SetTextColor(1, 1, 1) end
    row.cost:SetText(ns.MoneyText(data.cost))
    row.value:SetText(ns.MoneyText(data.value) .. (data.partial and "+" or ""))
    row.profit:SetText(ns.GainText(data.profit))
    row.roi:SetText(roiText(data.roi))
    row.selectedTex:SetShown(selected ~= nil and selected.key == data.key)
end

local function initAuction(row, data)
    if not row.price then
        text(row, "profit", "GameFontHighlightSmall", "RIGHT", -4, 110)
        text(row, "timeLeft", "GameFontHighlightSmall", "RIGHT", -120, 80)
        text(row, "price", "GameFontHighlightSmall", "RIGHT", -236, 110)
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", 8, 0)
        row.name:SetPoint("RIGHT", row.price, "LEFT", -6, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row:SetScript("OnEnter", function(self)
            if not (self.data and self.data.link) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(self.data.link)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    row.data = data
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

local function heading(parent, label, point, x, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint(point, x, y)
    fs:SetText(label)
    return fs
end

-- The Profit and ROI headings: click one to sort by it. The one sorted by is white.
local sortHeadings = {}

local function updateSortHeadings()
    for key, b in pairs(sortHeadings) do
        local c = (ns.settings.deSort or "profit") == key and HIGHLIGHT_FONT_COLOR or NORMAL_FONT_COLOR
        b.label:SetTextColor(c.r, c.g, c.b)
    end
end

function sortHeading(key, label, x, explain)
    local b = CreateFrame("Button", nil, page)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.label:SetText(label)
    b.label:SetPoint("TOPRIGHT")
    b:SetSize((tonumber(b.label:GetStringWidth()) or 40) + 4, 14)
    b:SetPoint("TOPRIGHT", x, -34) -- where the other headings sit
    b:SetScript("OnClick", function()
        ns.settings.deSort = key
        updateSortHeadings()
        redraw()
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Sort by " .. label)
        GameTooltip:AddLine(explain, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    sortHeadings[key] = b
    updateSortHeadings()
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

    page = CreateFrame("Frame", "DisenchantValueAHPage", AuctionHouseFrame)
    page:SetPoint("TOPLEFT", 4, -26)
    page:SetPoint("BOTTOMRIGHT", -4, 28)
    -- Above the Sell page's item slot and Post button (frame level 350 in Blizzard's XML),
    -- below Blizzard's dialogs and overlays (1000).
    page:SetFrameLevel((tonumber(AuctionHouseFrame:GetFrameLevel()) or 1) + 500)
    page:EnableMouse(true)
    page:Hide()
    local bg = page:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.05, 1)

    -- Bottom bar: Show all, the footer, Buy.
    buyButton = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    buyButton:SetSize(240, 22)
    buyButton:SetPoint("BOTTOMRIGHT", -6, 4)
    buyButton:SetScript("OnClick", buy)
    buyButton:SetMotionScriptsWhileDisabled(true)
    buyButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Buy cheapest")
        GameTooltip:AddLine("Buys the cheapest auction of this item that makes a profit, one per click. When none is left it moves on to the next item. Purchases arrive by mail.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    buyButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

    showAllBox = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    showAllBox:SetSize(22, 22)
    showAllBox:SetPoint("BOTTOMLEFT", 6, 4)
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
    footer:SetPoint("LEFT", showAllBox, "RIGHT", 80, 0)
    footer:SetPoint("RIGHT", buyButton, "LEFT", -8, 0)
    footer:SetJustifyH("LEFT")

    -- Live auctions, above the bottom bar.
    local auctionArea = CreateFrame("Frame", nil, page, "InsetFrameTemplate")
    auctionArea:SetPoint("BOTTOMLEFT", 4, 32)
    auctionArea:SetPoint("BOTTOMRIGHT", -4, 32)
    auctionArea:SetHeight(170)
    auctionsTitle = heading(page, "Auctions right now", "BOTTOMLEFT", 10, 32 + 170 + 4)
    heading(page, "Buyout", "BOTTOMRIGHT", -4 - 22 - 236, 32 + 170 + 4)
    heading(page, "Time left", "BOTTOMRIGHT", -4 - 22 - 120, 32 + 170 + 4)
    heading(page, "Profit", "BOTTOMRIGHT", -4 - 22 - 4, 32 + 170 + 4)
    auctionBox = ns.ScrollList(auctionArea, { extent = AUCTION_H, init = initAuction })
    auctionText = auctionArea:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    auctionText:SetPoint("CENTER")

    -- The profit list, filling the rest.
    local listArea = CreateFrame("Frame", nil, page, "InsetFrameTemplate")
    -- Below the window's portrait, which covers the page's top left corner.
    local intro = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    intro:SetPoint("TOPLEFT", 64, -8)
    intro:SetPoint("TOPRIGHT", -8, -8)
    intro:SetJustifyH("LEFT")
    intro:SetText("Items on the auction house that are worth more disenchanted than their cheapest buyout, from your last scan. Click one to see its auctions now.")
    listArea:SetPoint("TOPLEFT", 4, -50)
    listArea:SetPoint("TOPRIGHT", -4, -50)
    listArea:SetPoint("BOTTOM", auctionArea, "TOP", 0, 22)
    local shift = ROI_W + 6
    heading(page, "Item", "TOPLEFT", 64, -34)
    heading(page, "Cheapest buyout", "TOPRIGHT", -4 - 22 - 236 - shift, -34)
    heading(page, "Disenchant value", "TOPRIGHT", -4 - 22 - 120 - shift, -34)
    sortHeading("profit", "Profit", -4 - 22 - 4 - shift, "Most profit first.")
    sortHeading("roi", "ROI", -4 - 22 - 4,
        "Best return on what you pay first: profit as a share of the cheapest buyout.")
    listBox = ns.ScrollList(listArea, { extent = ROW_H, init = initRow })
    emptyText = listArea:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("CENTER")
    emptyText:SetWidth(500)

    -- The tab template adds every tab to its parent's Tabs (parentArray), so the tab's
    -- parent is a frame of ours: AuctionHouseFrame.Tabs must stay Blizzard's own.
    local holder = CreateFrame("Frame", nil, AuctionHouseFrame)
    holder:SetAllPoints()
    tab = CreateFrame("Button", "DisenchantValueAHTab", holder, "AuctionHouseFrameTabTemplate")
    tab:SetText("Disenchant")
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
    selected, auctions, searching, waitingKeyInfo, pending = nil, nil, nil, nil, nil
    token = token + 1
    buyToken = buyToken + 1
end)
ns.On("ITEM_SEARCH_RESULTS_UPDATED", onResults)
ns.On("ITEM_SEARCH_RESULTS_ADDED", onResults)
ns.On("ITEM_KEY_ITEM_INFO_RECEIVED", function(itemID)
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
