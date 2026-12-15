-- The search window (/av): every item with auction data for this realm and faction (or,
-- with the Neutral AH box ticked, the realm's neutral auction house), best fuzzy match first, with its current low and median and its 7-day median. Rows come from
-- Search.Rows; this file only draws them. Laid out like GlobalInventory's window.
local _, ns = ...
local Window = {}
ns.Window = Window

local WIDTH, VISIBLE_ROWS = 520, 15
local ROW_HEIGHT, ICON_SIZE, HEADER_HEIGHT = 22, 18, 16
local HEIGHT = 82 + HEADER_HEIGHT + VISIBLE_ROWS * ROW_HEIGHT + 8
local COL_W = 92 -- each price column, right-aligned
local GREY = "|cff808080"
local COLUMNS = { { "low", "Low" }, { "med", "Median" }, { "week", "7-day median" } }

local frame, scrollBox, searchBox, neutralToggle
local pending = false
-- A name that wasn't loaded has arrived: redraw (only while the window is shown).
local function namesLoaded() Window:QueueRefresh() end

-- "item:<id>:0:0:0:0:0:<suffix>" for a "<id>:<suffix>" key; the plain ID otherwise.
local function itemString(key)
    local id, suffix = key:match("^(%d+):(%-?%d+)$")
    if id then return ("item:%s:0:0:0:0:0:%s"):format(id, suffix) end
    return "item:" .. key
end

-- The saved name, else the client's (an item scanned before names were saved). A plain
-- item's name is saved once known; a suffix item's base name only finds it, so it isn't.
-- An item the client hasn't loaded is asked for, and the window redrawn when it arrives.
local function nameOf(key)
    local saved = ns.db:Name(key)
    if saved then return saved end
    local id = tonumber(key:match("^(%d+)"))
    local name = id and ns.ItemName(id, namesLoaded)
    if name and not key:find(":") then ns.db:SetName(key, name) end
    return name
end

local function money(copper)
    if copper == nil then return GREY .. "?|r" end
    return GetMoneyString(math.floor(copper + 0.5), true)
end

local function ago(t)
    local s = math.max(0, ns.Now() - t)
    if s < 3600 then return ("%d min ago"):format(math.floor(s / 60)) end
    if s < 86400 then return ("%d h ago"):format(math.floor(s / 3600)) end
    return ("%d d ago"):format(math.floor(s / 86400))
end

local function showItemTooltip(row)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(itemString(row.data.key))
    if row.data.none then
        GameTooltip:AddLine("The latest full scan didn't list it.", 0.6, 0.6, 0.6, true)
    end
    GameTooltip:Show()
end

local function onRowClick(row)
    local _, link = C_Item.GetItemInfo(itemString(row.data.key))
    if link then HandleModifiedItemClick(link) end
end

local function buildRow(row)
    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetSize(ICON_SIZE, ICON_SIZE)
    row.Icon:SetPoint("LEFT", 4, 0)

    row.cols = {}
    for i = #COLUMNS, 1, -1 do
        local t = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        t:SetSize(COL_W, ROW_HEIGHT)
        t:SetJustifyH("RIGHT")
        t:SetWordWrap(false)
        if i == #COLUMNS then
            t:SetPoint("RIGHT", -6, 0)
        else
            t:SetPoint("RIGHT", row.cols[i + 1], "LEFT", 0, 0)
        end
        row.cols[i] = t
    end

    row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)
    row.Name:SetPoint("LEFT", row.Icon, "RIGHT", 6, 0)
    row.Name:SetPoint("RIGHT", row.cols[1], "LEFT", -6, 0)

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)

    row:SetScript("OnEnter", showItemTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", onRowClick)
end

local function initRow(row, data)
    if not row.Icon then buildRow(row) end
    row.data = data
    row.Icon:SetTexture(data.itemID and C_Item.GetItemIconByID(data.itemID) or 134400)
    local quality = data.itemID and C_Item.GetItemQualityByID(data.itemID)
    local color = quality and ITEM_QUALITY_COLORS[quality]
    if color and not data.unnamed then
        row.Name:SetTextColor(color.r, color.g, color.b)
    else
        row.Name:SetTextColor(0.6, 0.6, 0.6)
    end
    row.Name:SetText(data.name)
    if data.none then
        row.cols[1]:SetText(GREY .. "none listed|r")
        row.cols[2]:SetText("")
    else
        row.cols[1]:SetText(money(data.low))
        row.cols[2]:SetText(money(data.med))
    end
    row.cols[3]:SetText(money(data.week))
end

local function savePosition()
    local point, _, _, x, y = frame:GetPoint()
    ns.settings.windowPoint, ns.settings.windowX, ns.settings.windowY = point, x, y
end

local function create()
    frame = CreateFrame("Frame", "AuctionValueFrame", UIParent, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_HideButtonBar(frame)
    frame:SetTitle("AuctionValue")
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
    table.insert(UISpecialFrames, "AuctionValueFrame") -- Esc closes it

    searchBox = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
    searchBox:SetSize(WIDTH - 40, 20)
    searchBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -30)
    searchBox:SetAutoFocus(false)
    searchBox:HookScript("OnTextChanged", function() Window:Refresh() end)

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -56)
    frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 28)

    -- Column headers, over the price columns (the scroll bar takes the right 22 px).
    local prev
    for i = #COLUMNS, 1, -1 do
        local h = frame.Inset:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        h:SetSize(COL_W, HEADER_HEIGHT)
        h:SetJustifyH("RIGHT")
        h:SetText(COLUMNS[i][2])
        if prev then
            h:SetPoint("RIGHT", prev, "LEFT", 0, 0)
        else
            h:SetPoint("TOPRIGHT", frame.Inset, "TOPRIGHT", -(22 + 6 + 4), -4)
        end
        prev = h
    end

    scrollBox = CreateFrame("Frame", nil, frame.Inset, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", 4, -(4 + HEADER_HEIGHT))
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

    frame.Footer = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.Footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 9)
    frame.Footer:SetJustifyH("LEFT")

    -- Bottom right, opposite the footer: list the neutral auction house's prices instead.
    neutralToggle = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    neutralToggle:SetSize(22, 22)
    neutralToggle.label = neutralToggle:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    neutralToggle.label:SetText("Neutral AH")
    neutralToggle.label:SetPoint("RIGHT", neutralToggle, "LEFT", -2, 0)
    neutralToggle:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -8, 3)
    local labelW = tonumber(neutralToggle.label:GetStringWidth()) or 60
    neutralToggle:SetHitRectInsets(-(labelW + 4), 0, 0, 0) -- the label clicks too
    neutralToggle:SetScript("OnClick", function() Window:Refresh() end)
    neutralToggle:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Neutral AH")
        GameTooltip:AddLine("List the prices of the neutral auction houses (Booty Bay, Gadgetzan, Everlook) instead of your faction's. Both factions' characters share them.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    neutralToggle:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.Footer:SetPoint("RIGHT", neutralToggle.label, "LEFT", -8, 0)
end

function Window:Refresh()
    if not (frame and frame:IsShown()) then return end
    local neutral = neutralToggle:GetChecked()
    local group = ns.MarketGroup(neutral)
    local query = searchBox:GetText()
    local rows = group and ns.Search.Rows(ns.db, group, query, nameOf, ns.Now()) or {}
    scrollBox:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
    if #rows == 0 then
        frame.Empty:SetText(query == "" and (neutral and "No neutral auction data yet. Scan at a neutral auction house."
            or "No auction data yet. Scan at the auction house.") or "Nothing matches.")
    end
    frame.Empty:SetShown(#rows == 0)
    local last = group and ns.db.data.groups[group] and ns.db.data.groups[group].lastScan
    frame.Footer:SetText(("%d items · Last full scan: %s"):format(#rows, last and ago(last) or "never"))
end

-- New data and loaded item names arrive in bursts; redraw once per frame.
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
    if AuctionValueAPI then AuctionValueAPI.OnChange(function() Window:QueueRefresh() end) end
end)
