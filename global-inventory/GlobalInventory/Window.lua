-- The search window (/gi): every item the group owns, best fuzzy match first, with
-- per-character rows under an item when you click it. Rows come from Search.Rows; this
-- file only draws them.
local _, ns = ...
local Window = {}
ns.Window = Window

local WIDTH, VISIBLE_ROWS = 400, 15
local ROW_HEIGHT, ICON_SIZE = 22, 18
local HEIGHT = 82 + VISIBLE_ROWS * ROW_HEIGHT + 8
local INDENT = 28

local frame, scrollBox, searchBox, goldButton, boundToggle
local expanded = {} -- itemID -> true; kept while the window is closed, for the session
local pending = false

local function showItemTooltip(row)
    local data = row.data
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if data.link then
        GameTooltip:SetHyperlink(data.link)
    else
        GameTooltip:SetItemByID(data.itemID)
    end
    GameTooltip:Show()
end

local function onRowClick(row)
    local data = row.data
    if data.kind == "item" and data.link and HandleModifiedItemClick(data.link) then return end
    expanded[data.itemID] = not expanded[data.itemID] or nil
    Window:Refresh()
end

local function buildRow(row)
    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetSize(ICON_SIZE, ICON_SIZE)
    row.Icon:SetPoint("LEFT", 4, 0)

    row.Total = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Total:SetPoint("RIGHT", -6, 0)
    row.Total:SetJustifyH("RIGHT")

    row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)

    row:SetScript("OnEnter", function(self)
        if self.data.kind == "item" then showItemTooltip(self) end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", onRowClick)
end

local function initRow(row, data)
    if not row.Icon then buildRow(row) end
    row.data = data
    row.Name:ClearAllPoints()
    row.Name:SetPoint("RIGHT", row.Total, "LEFT", -6, 0)
    if data.kind == "item" then
        row.Icon:SetTexture(data.icon)
        row.Icon:Show()
        row.Name:SetPoint("LEFT", row.Icon, "RIGHT", 6, 0)
        row.Name:SetFontObject("GameFontNormal")
        local color = data.quality and ITEM_QUALITY_COLORS[data.quality]
        if color then row.Name:SetTextColor(color.r, color.g, color.b) else row.Name:SetTextColor(1, 1, 1) end
        row.Name:SetText(data.name)
        row.Total:SetText(data.total)
    else
        row.Icon:Hide()
        row.Name:SetPoint("LEFT", row, "LEFT", INDENT, 0)
        row.Name:SetFontObject("GameFontHighlightSmall")
        row.Name:SetTextColor(1, 1, 1)
        row.Name:SetText(("%s  %d"):format(data.name or "?", data.total))
        row.Total:SetText("|cff999999" .. (data.text or "") .. "|r")
    end
end

local function showGoldTooltip(self)
    local _, list = ns.store:Gold(ns.group)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Gold")
    for _, entry in ipairs(list) do
        GameTooltip:AddDoubleLine(entry.name, GetMoneyString(entry.gold), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    GameTooltip:Show()
end

local function savePosition()
    local point, _, _, x, y = frame:GetPoint()
    ns.settings.windowPoint, ns.settings.windowX, ns.settings.windowY = point, x, y
end

local function create()
    frame = CreateFrame("Frame", "GlobalInventoryFrame", UIParent, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_HideButtonBar(frame)
    frame:SetTitle("GlobalInventory")
    frame:SetSize(WIDTH, HEIGHT)
    local s = ns.settings
    frame:SetPoint(s.windowPoint, UIParent, s.windowPoint, s.windowX, s.windowY)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        savePosition()
    end)
    -- Typing goes straight into the search box.
    frame:SetScript("OnShow", function()
        searchBox:SetFocus()
        Window:Refresh()
    end)
    frame:Hide()
    table.insert(UISpecialFrames, "GlobalInventoryFrame") -- Esc closes it

    searchBox = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
    searchBox:SetSize(WIDTH - 40, 20)
    searchBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -30)
    searchBox:SetAutoFocus(false)
    searchBox:HookScript("OnTextChanged", function() Window:Refresh() end)

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -56)
    frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 28)

    scrollBox = CreateFrame("Frame", nil, frame.Inset, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", 4, -4)
    scrollBox:SetPoint("BOTTOMRIGHT", -22, 4)
    local scrollBar = CreateFrame("EventFrame", nil, frame.Inset, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 6, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 6, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(ROW_HEIGHT)
    view:SetElementInitializer("Button", initRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

    frame.Empty = frame.Inset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.Empty:SetPoint("CENTER")
    frame.Empty:SetWidth(WIDTH - 60)

    goldButton = CreateFrame("Button", nil, frame)
    goldButton:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 8, 4)
    goldButton:SetHeight(20)
    goldButton:SetScript("OnEnter", showGoldTooltip)
    goldButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.Footer = goldButton:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.Footer:SetPoint("LEFT", 4, 0)
    frame.Footer:SetJustifyH("LEFT")

    -- Bottom right, opposite the gold: whether other characters' soulbound items are listed.
    boundToggle = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    boundToggle:SetSize(22, 22)
    boundToggle.label = boundToggle:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    boundToggle.label:SetText("Alts' soulbound items")
    boundToggle.label:SetPoint("RIGHT", boundToggle, "LEFT", -2, 0)
    boundToggle:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -8, 3)
    local labelW = tonumber(boundToggle.label:GetStringWidth()) or 110
    boundToggle:SetHitRectInsets(-(labelW + 4), 0, 0, 0) -- the label clicks too
    boundToggle:SetChecked(ns.settings.showAltBound)
    boundToggle:SetScript("OnClick", function(self)
        ns.settings.showAltBound = self:GetChecked() and true or false
        Window:Refresh()
    end)
    boundToggle:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Alts' soulbound items")
        GameTooltip:AddLine("List items your other characters can't trade or mail: soulbound in their bags or bank, or worn. Yours are always listed.", 1, 1, 1, true)
        GameTooltip:AddLine("A character's bank is checked on its next bank visit.", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    boundToggle:SetScript("OnLeave", function() GameTooltip:Hide() end)
    goldButton:SetPoint("RIGHT", boundToggle.label, "LEFT", -8, 0)
end

-- Names recorded without one (an item not loaded when it was seen) are asked for when
-- shown; storing them redraws the window through the store's change listener.
local function storeNames(itemIDs)
    for _, id in ipairs(itemIDs) do ns.store:SetItemInfo(id, { name = C_Item.GetItemNameByID(id) }) end
end

function Window:Refresh()
    if not (frame and frame:IsShown()) then return end
    local query = searchBox:GetText()
    local opts = not ns.settings.showAltBound and { hideBoundOf = ns.guid } or nil
    local rows = ns.Search.Rows(ns.store, ns.group, query, expanded, ns.Now(), opts)
    for _, row in ipairs(rows) do
        local info = row.kind == "item" and ns.store:ItemInfo(row.itemID)
        if info and not info.name then ns.ItemName(row.itemID, storeNames) end
    end
    scrollBox:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
    if #rows == 0 then
        frame.Empty:SetText(query == "" and "No items recorded yet." or "Nothing matches.")
    end
    frame.Empty:SetShown(#rows == 0)
    frame.Footer:SetText("Gold: " .. GetMoneyString((ns.store:Gold(ns.group))))
end

-- Store changes arrive in bursts, often with nothing new; redraw once per frame.
function Window:QueueRefresh()
    if pending or not (frame and frame:IsShown()) then return end
    pending = true
    C_Timer.After(0, function()
        pending = false
        Window:Refresh()
    end)
end

function Window:Toggle()
    if not frame then create() end
    frame:SetShown(not frame:IsShown())
end

function Window:Open(query)
    if not frame then create() end
    searchBox:SetText(query or "")
    frame:Show()
    self:Refresh()
end

ns.OnLoaded(function()
    ns.store:OnChange(function() Window:QueueRefresh() end)
end)
