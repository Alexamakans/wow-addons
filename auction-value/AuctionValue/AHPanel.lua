-- AHPanel: the shopping panel docked to the right of the auction house. One row per item
-- still to buy, from the registered shopping sources and the shown shopping lists, merged by
-- Shopping.Merge (the Merge box picks one row per item or one per source). Clicking a row
-- (or Next) opens that item's buy page.
local _, ns = ...

local AHPanel = {}
ns.AHPanel = AHPanel

local ROW_H = 44
local frame, scrollBox, nextButton, mergeToggle
local open = false      -- the auction house is open
local current = nil     -- id of the row last opened (see rowID)
local retryItemID = nil -- waiting for ITEM_KEY_ITEM_INFO_RECEIVED before opening this item
local retryFill = nil   -- the fill row id to use on that retry
local awaiting = nil    -- { itemID, rowID }: a commodity whose quantity is filled on its results

local function consolidated() return ns.settings.shoppingMerge ~= false end

local function rowID(row)
    if consolidated() then return row.key end
    return row.key .. "|" .. tostring(row.parts[1].source)
end

-- How many of itemID this character has: GlobalInventory's bags + bank + mail when present,
-- else bags only (the bank-inclusive GetItemCount form is unverified on Forever). A suffixed
-- key counts by its itemID too, an acceptable approximation.
local function haveCount(itemID)
    local GI = _G.GlobalInventoryAPI
    if GI and GI.Holdings and UnitGUID then
        local me = UnitGUID("player")
        for _, h in ipairs(GI.Holdings(itemID) or {}) do
            if h.guid == me then return (h.bags or 0) + (h.bank or 0) + (h.mail or 0) end
        end
        return 0
    end
    return (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(itemID)) or 0
end

local function listCost(key, count, itemID)
    local api = _G.AuctionValueAPI
    if api and api.CostFor then
        local cost, available = api.CostFor(key, count)
        if cost then return cost, available end
    end
    local unit = ns.Price and ns.Price.Buy(key, "curLow")
    if type(unit) == "number" then return unit * count end
end

local function rows()
    local all, fromStock = {}, {}
    for _, src in ipairs(ns.API.ShoppingSources()) do
        local ok, list = pcall(src.fn)
        if ok and type(list) == "table" then
            for _, r in ipairs(list) do
                if r.itemID then
                    -- count 0 rows only reserve stock (fromStock); they are not shown.
                    if r.count and r.count > 0 then
                        all[#all + 1] = { key = tostring(r.itemID), itemID = r.itemID, count = r.count,
                            cost = r.cost, available = r.available, source = src.name, note = r.note }
                    end
                    if r.fromStock then fromStock[r.itemID] = (fromStock[r.itemID] or 0) + r.fromStock end
                end
            end
        end
    end
    local lists = ns.lists:All()
    local have = {}
    for _, list in ipairs(lists) do
        if list.show ~= false then
            for _, item in ipairs(list.items) do
                if have[item.key] == nil then
                    have[item.key] = haveCount(tonumber(item.key:match("^(%d+)")))
                end
            end
        end
    end
    for _, r in ipairs(ns.Shopping.ListRows(lists, have, fromStock)) do
        r.cost, r.available = listCost(r.key, r.count, r.itemID)
        all[#all + 1] = r
    end
    local merged = ns.Shopping.Merge(all, consolidated())
    for _, m in ipairs(merged) do m.id = rowID(m) end
    return merged
end

-- "×N for <list>" / the source's note for one part; "×N (a 3, b 2)" for several.
local function needText(row)
    local n = math.floor(row.count)
    if #row.parts == 1 then
        local p = row.parts[1]
        return p.note or ("×" .. n .. " for " .. tostring(p.source))
    end
    local bits = {}
    for _, p in ipairs(row.parts) do bits[#bits + 1] = tostring(p.source) .. " " .. math.floor(p.count) end
    return "×" .. n .. " (" .. table.concat(bits, ", ") .. ")"
end

-- Opening an item's buy page -----------------------------------------------------------------

-- SelectBrowseResult reads GetItemKeyInfo(key).isCommodity unguarded, so the info must exist.
local function openItem(itemID, fillID)
    if not (AuctionHouseFrame and C_AuctionHouse) then return end
    local key = C_AuctionHouse.MakeItemKey(itemID)
    local info = C_AuctionHouse.GetItemKeyInfo(key)
    if not info then
        retryItemID, retryFill = itemID, fillID -- ITEM_KEY_ITEM_INFO_RECEIVED brings us back
        return
    end
    retryItemID = nil
    awaiting = info.isCommodity and fillID and { itemID = itemID, rowID = fillID } or nil
    AuctionHouseFrame:SelectBrowseResult({ itemKey = key, minPrice = 0 })
end

local function currentCount(id)
    for _, r in ipairs(rows()) do
        if r.id == id then return r.count end
    end
end

local function openRow(row)
    current = row.id
    -- A suffixed key opens the plain item and never fills a quantity.
    openItem(row.itemID, not row.key:find(":", 1, true) and row.id or nil)
    AHPanel.Redraw()
end

local function nextRow()
    for _, r in ipairs(rows()) do
        if r.id ~= current then return r end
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
    row.cost:SetText(ns.MoneyText(buy.cost, true))
    local short = buy.available and buy.available < buy.count
    row.short:SetText(short and ("only " .. buy.available .. " listed") or "")
    row.selected:SetShown(buy.id == current)
end

-- Frame -----------------------------------------------------------------------------------------

local function build()
    frame = CreateFrame("Frame", "AuctionValueShoppingPanel", AuctionHouseFrame, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_ShowButtonBar(frame)
    frame:SetSize(260, AuctionHouseFrame:GetHeight())
    frame:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 2, 0)
    frame:SetTitle("Shopping")

    nextButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    nextButton:SetSize(100, 22)
    nextButton:SetPoint("BOTTOMRIGHT", -6, 4)
    nextButton:SetText("Next")
    nextButton:SetScript("OnClick", function()
        local b = nextRow()
        if b then openRow(b) end
    end)

    mergeToggle = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    mergeToggle:SetSize(22, 22)
    mergeToggle.label = mergeToggle:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    mergeToggle.label:SetText("Merge")
    mergeToggle.label:SetPoint("LEFT", mergeToggle, "RIGHT", 2, 0)
    mergeToggle:SetPoint("LEFT", frame, "BOTTOMLEFT", 8, 15)
    mergeToggle:SetHitRectInsets(0, -((tonumber(mergeToggle.label:GetStringWidth()) or 36) + 4), 0, 0)
    mergeToggle:SetScript("OnClick", function(self)
        ns.settings.shoppingMerge = self:GetChecked() and true or false
        ns.API.ShoppingChanged()
    end)
    mergeToggle:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Merge")
        GameTooltip:AddLine("One row per item (ticked), or one row per source and list (unticked).", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    mergeToggle:SetScript("OnLeave", function() GameTooltip:Hide() end)

    scrollBox = ns.ScrollList(frame.Inset, { extent = ROW_H, init = initRow, right = 20, gap = 4 })
end

function AHPanel.Redraw()
    if not open then
        if frame then frame:Hide() end
        return
    end
    local list = rows()
    if not (#list > 0 and AuctionHouseFrame) then
        if frame then frame:Hide() end
        return
    end
    if not frame then build() end
    mergeToggle:SetChecked(consolidated())
    frame:Show()
    scrollBox:SetDataProvider(CreateDataProvider(list), ScrollBoxConstants.RetainScrollPosition)
    nextButton:SetEnabled(nextRow() ~= nil)
end

ns.API.OnShoppingChanged(AHPanel.Redraw)

ns.OnLoaded(function()
    if _G.AuctionValueAPI then AuctionValueAPI.OnChange(AHPanel.Redraw) end
    if _G.GlobalInventoryAPI and GlobalInventoryAPI.OnChange then GlobalInventoryAPI.OnChange(AHPanel.Redraw) end
end)

ns.On("BAG_UPDATE_DELAYED", AHPanel.Redraw)

ns.On("AUCTION_HOUSE_SHOW", function()
    open = true
    current, retryItemID, retryFill, awaiting = nil, nil, nil, nil
    AHPanel.Redraw()
end)

ns.On("AUCTION_HOUSE_CLOSED", function()
    open = false
    current, retryItemID, retryFill, awaiting = nil, nil, nil, nil
    AHPanel.Redraw()
end)

ns.On("ITEM_KEY_ITEM_INFO_RECEIVED", function(itemID)
    if retryItemID and retryItemID == itemID then
        openItem(itemID, retryFill)
    end
end)

-- Fill in how many of the opened commodity are needed. Blizzard's buy list owns the selected
-- quantity (and re-announces it on every refresh), so it is set through the same
-- CommoditiesQuantitySelectionChanged event Blizzard uses, which also prices it. Done on
-- the first update and again when the full results are received (that one ends the wait).
local function fillQuantity(itemID, last)
    if not (awaiting and awaiting.itemID == itemID) then return end
    local count = math.floor(currentCount(awaiting.rowID) or 0)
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
