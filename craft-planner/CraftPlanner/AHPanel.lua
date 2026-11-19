-- AHPanel: the shopping list docked to the right of the auction house. One row per item
-- still to buy, for this character's queue and other characters' (bought here, then mailed;
-- soulbound items are left out); clicking a row (or Next) opens that item's buy page. Purchases arrive by
-- mail, so rows count down through State.OnChange once GlobalInventory sees the mail.
-- It only reads State; listeners redraw and never call ns.Refresh.
local _, ns = ...

local AHPanel = {}
ns.AHPanel = AHPanel

local ROW_H = 44
local frame, scrollBox, nextButton
local open = false      -- the auction house is open
local current = nil     -- itemID of the row last opened
local retryItemID = nil -- waiting for ITEM_KEY_ITEM_INFO_RECEIVED before opening this item
local awaiting = nil    -- { itemID, count }: a commodity whose quantity is filled on its results

-- This character's buys and other characters' mailable ones, one row per item.
local function buys()
    return ns.State and ns.State.ShoppingList(AHPanel.Redraw) or {}
end

-- "×36 still needed", plus who else it's for: " for Ana Smith" when it's all theirs,
-- " (6 for Ana Smith)" when some is mine; several others are counted, not named.
local function needText(buy)
    local text = "×" .. math.floor(buy.count) .. " still needed"
    local others, n = buy.others or {}, 0
    for _, o in ipairs(others) do n = n + o.count end
    if #others == 0 then return text end
    local whom = #others == 1 and (ns.State.NameOf(others[1].guid) or "?") or (#others .. " characters")
    if n >= buy.count then return text .. " for " .. whom end
    return text .. " (" .. math.floor(n) .. " for " .. whom .. ")"
end

-- Opening an item's buy page -----------------------------------------------------------------

-- SelectBrowseResult reads GetItemKeyInfo(key).isCommodity unguarded, so the info must exist.
local function openItem(itemID, count)
    if not (AuctionHouseFrame and C_AuctionHouse) then return end
    local key = C_AuctionHouse.MakeItemKey(itemID)
    local info = C_AuctionHouse.GetItemKeyInfo(key)
    if not info then
        retryItemID = itemID -- ITEM_KEY_ITEM_INFO_RECEIVED brings us back
        return
    end
    retryItemID = nil
    awaiting = info.isCommodity and { itemID = itemID, count = count } or nil
    AuctionHouseFrame:SelectBrowseResult({ itemKey = key, minPrice = 0 })
end

local function currentCount()
    for _, b in ipairs(buys()) do
        if b.itemID == current then return b.count end
    end
end

local function openRow(buy)
    current = buy.itemID
    openItem(buy.itemID, buy.count)
    AHPanel.Redraw()
end

local function nextBuy()
    for _, b in ipairs(buys()) do
        if b.itemID ~= current then return b end
    end
end

-- Rows ----------------------------------------------------------------------------------------

local function initRow(row, buy)
    if not row.name then
        row:SetHeight(ROW_H)
        row:RegisterForClicks("LeftButtonUp")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(32, 32)
        row.icon:SetPoint("LEFT", 4, 0)
        row.cost = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.cost:SetPoint("TOPRIGHT", -4, -8) -- on the name's line, so the lines below get the full width
        row.cost:SetJustifyH("RIGHT")
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, -1)
        row.name:SetPoint("RIGHT", row.cost, "LEFT", -6, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.need = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.need:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
        row.need:SetPoint("RIGHT", -4, 0)
        row.need:SetJustifyH("LEFT")
        row.need:SetWordWrap(false)
        row.short = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.short:SetPoint("TOPLEFT", row.need, "BOTTOMLEFT", 0, -1)
        row.short:SetJustifyH("LEFT")
        row.short:SetTextColor(1, 0.2, 0.2)
        row.selected = row:CreateTexture(nil, "BACKGROUND")
        row.selected:SetAllPoints()
        row.selected:SetColorTexture(1, 0.82, 0, 0.15)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row:SetScript("OnEnter", function(self)
            if self.buy then
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:SetItemByID(self.buy.itemID)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:SetScript("OnClick", function(self) if self.buy then openRow(self.buy) end end)
    end
    row.buy = buy
    row.icon:SetTexture(C_Item.GetItemIconByID and C_Item.GetItemIconByID(buy.itemID))
    row.name:SetText(ns.ItemName(buy.itemID, AHPanel.Redraw) or ("item:" .. buy.itemID))
    row.need:SetText(needText(buy))
    row.cost:SetText(buy.cost and GetMoneyString(math.floor(buy.cost), true) or "?")
    local short = buy.available and buy.available < buy.count
    row.short:SetText(short and ("only " .. buy.available .. " listed") or "")
    row.selected:SetShown(buy.itemID == current)
end

-- Frame -----------------------------------------------------------------------------------------

local function build()
    frame = CreateFrame("Frame", "CraftPlannerAHPanel", AuctionHouseFrame, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_ShowButtonBar(frame)
    frame:SetSize(260, AuctionHouseFrame:GetHeight())
    frame:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 2, 0)
    frame:SetTitle("Craft Queue")

    nextButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    nextButton:SetSize(100, 22)
    nextButton:SetPoint("BOTTOMRIGHT", -6, 4)
    nextButton:SetText("Next")
    nextButton:SetScript("OnClick", function()
        local b = nextBuy()
        if b then openRow(b) end
    end)

    scrollBox = CreateFrame("Frame", nil, frame.Inset, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", 4, -4)
    scrollBox:SetPoint("BOTTOMRIGHT", -20, 4)
    local scrollBar = CreateFrame("EventFrame", nil, frame.Inset, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 4, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 4, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(ROW_H)
    view:SetElementInitializer("Button", initRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
end

function AHPanel.Redraw()
    if not ns.State then return end
    local list = buys()
    if not (open and #list > 0 and AuctionHouseFrame) then
        if frame then frame:Hide() end
        return
    end
    if not frame then build() end
    frame:Show()
    scrollBox:SetDataProvider(CreateDataProvider(list), ScrollBoxConstants.RetainScrollPosition)
    nextButton:SetEnabled(nextBuy() ~= nil)
end

ns.OnRefresh(AHPanel.Redraw)

ns.OnLoaded(function()
    ns.State.OnChange(AHPanel.Redraw)
end)

ns.On("AUCTION_HOUSE_SHOW", function()
    open = true
    current, retryItemID, awaiting = nil, nil, nil
    AHPanel.Redraw()
end)

ns.On("AUCTION_HOUSE_CLOSED", function()
    open = false
    current, retryItemID, awaiting = nil, nil, nil
    AHPanel.Redraw()
end)

ns.On("ITEM_KEY_ITEM_INFO_RECEIVED", function(itemID)
    if retryItemID and retryItemID == itemID then
        openItem(itemID, currentCount() or 1)
    end
end)

-- Fill in how many of the opened commodity are needed. Blizzard's buy list owns the selected
-- quantity (and re-announces it on every refresh), so it is set through the same
-- CommoditiesQuantitySelectionChanged event Blizzard uses, which also prices it. Done on
-- the first update and again when the full results are received (that one ends the wait).
local function fillQuantity(itemID, last)
    if not (awaiting and awaiting.itemID == itemID) then return end
    local count = math.floor(currentCount() or awaiting.count)
    if last then awaiting = nil end
    if count > 0 and AuctionHouseFrame and AuctionHouseFrame.TriggerEvent
        and AuctionHouseFrameMixin and AuctionHouseFrameMixin.Event then
        AuctionHouseFrame:TriggerEvent(AuctionHouseFrameMixin.Event.CommoditiesQuantitySelectionChanged, count)
    end
end

ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", function(itemID) fillQuantity(itemID, false) end)
ns.On("COMMODITY_SEARCH_RESULTS_RECEIVED", function(itemID) fillQuantity(itemID, true) end)

-- The panel is built once the auction house UI exists (it loads on demand).
ns.On("ADDON_LOADED", function(name)
    if name == "Blizzard_AuctionHouseUI" then AHPanel.Redraw() end
end)
