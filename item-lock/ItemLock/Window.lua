-- The locked items window (/itemlock): one row per locked item, with an Unlock button.
local _, ns = ...
local Window = {}
ns.Window = Window

local WIDTH, VISIBLE_ROWS = 340, 12
local ROW_HEIGHT, ICON_SIZE = 22, 18
local HEIGHT = 56 + VISIBLE_ROWS * ROW_HEIGHT + 12

local frame, scrollBox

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

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -30)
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
    frame.Empty:SetText("No locked items. Alt+click an item in your bags to lock it.")

    -- Scripts last: everything they use exists now.
    frame:SetScript("OnShow", redraw)
end

function Window:Refresh()
    if not (frame and frame:IsShown()) then return end
    local list = ns.Locks:List()
    scrollBox:SetDataProvider(CreateDataProvider(list), ScrollBoxConstants.RetainScrollPosition)
    frame.Empty:SetShown(#list == 0)
end

function Window:Toggle()
    if not frame then create() end
    frame:SetShown(not frame:IsShown())
end

ns.OnLoaded(function() ns.Locks:OnChange(redraw) end)
