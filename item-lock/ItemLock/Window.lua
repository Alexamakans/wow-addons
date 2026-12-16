-- The locked items window (/itemlock): one row per locked item, with an Unlock button,
-- and a search box that narrows the list by name (best matches first).
local _, ns = ...
local Window = {}
ns.Window = Window

local WIDTH, HEIGHT = 552, 501 -- about 18 rows
local ROW_HEIGHT, ICON_SIZE = 22, 18

local frame, scrollBox, searchBox

local function redraw() Window:Refresh() end

local function buildRow(row)
    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetSize(ICON_SIZE, ICON_SIZE)
    row.Icon:SetPoint("LEFT", 4, 0)

    row.Unlock = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.Unlock:SetSize(70, ROW_HEIGHT - 2)
    row.Unlock:SetPoint("RIGHT", -2, 0)
    row.Unlock:SetText("Unlock")
    row.Unlock:SetScript("OnClick", function() ns.Locks:Set(row.itemID, false) end)

    row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.Name:SetPoint("LEFT", row.Icon, "RIGHT", 6, 0)
    row.Name:SetPoint("RIGHT", row.Unlock, "LEFT", -6, 0)
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)

    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function initRow(row, itemID)
    if not row.Icon then buildRow(row) end
    row.itemID = itemID
    row.Icon:SetTexture(C_Item.GetItemIconByID(itemID))
    local color = ITEM_QUALITY_COLORS[C_Item.GetItemQualityByID(itemID) or 1]
    if color then row.Name:SetTextColor(color.r, color.g, color.b) else row.Name:SetTextColor(1, 1, 1) end
    row.Name:SetText(ns.ItemName(itemID, redraw) or ("item " .. itemID))
end

-- The locked items matching the search, best match first (ties by name), or all of
-- them in ID order without a search. Unloaded names match as "item <id>".
local function matches(list, query)
    query = strtrim(query or "")
    if query == "" then return list end
    local found = {}
    for _, id in ipairs(list) do
        local name = ns.ItemName(id, redraw) or ("item " .. id)
        local score = ns.FuzzyScore(query, name)
        if score then found[#found + 1] = { id = id, name = name, score = score } end
    end
    table.sort(found, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.name < b.name
    end)
    for i, f in ipairs(found) do found[i] = f.id end
    return found
end

local function create()
    frame = CreateFrame("Frame", "ItemLockFrame", UIParent, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_HideButtonBar(frame)
    frame:SetTitle("ItemLock")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    table.insert(UISpecialFrames, "ItemLockFrame") -- Esc closes it

    searchBox = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
    searchBox:SetSize(WIDTH - 40, 20)
    searchBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -30)
    searchBox:SetAutoFocus(false)
    searchBox:HookScript("OnTextChanged", redraw)

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -56)
    frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 8)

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

    -- Scripts last: everything they use exists now. Typing goes straight into the
    -- search box.
    frame:SetScript("OnShow", function()
        searchBox:SetFocus()
        redraw()
    end)
end

function Window:Refresh()
    if not (frame and frame:IsShown()) then return end
    local all = ns.Locks:List()
    local list = matches(all, searchBox:GetText())
    scrollBox:SetDataProvider(CreateDataProvider(list), ScrollBoxConstants.RetainScrollPosition)
    frame.Empty:SetText(#all == 0 and "No locked items. Alt+click an item in your bags to lock it."
        or "No locked items match your search.")
    frame.Empty:SetShown(#list == 0)
end

function Window:Toggle()
    if not frame then create() end
    frame:SetShown(not frame:IsShown())
end

ns.OnLoaded(function() ns.Locks:OnChange(redraw) end)
