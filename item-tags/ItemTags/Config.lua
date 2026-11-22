-- The configure window (/itemtags): one row per tag with a colour swatch, its name, how
-- many items have it and a Delete button; Add tag below the list.
local _, ns = ...
local Config = {}
ns.Config = Config

local WIDTH, VISIBLE_ROWS = 380, 10
local ROW_HEIGHT = 26
local HEIGHT = 56 + VISIBLE_ROWS * ROW_HEIGHT + 44

local frame, scrollBox
local focusTagID -- the tag whose name box gets focus on the next redraw (a new tag)

local function redraw() Config:Refresh() end

StaticPopupDialogs.ITEMTAGS_DELETE = {
    text = 'Delete the tag "%s"?%s',
    button1 = YES,
    button2 = NO,
    OnAccept = function(_, tagID) ns.Tags:Delete(tagID) end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

local function pickColor(tagID)
    local tag = ns.Tags:Get(tagID)
    if not tag then return end
    local r, g, b = ns.ParseColor(tag.color)
    ColorPickerFrame:SetupColorPickerAndShow({
        r = r or 1, g = g or 1, b = b or 1,
        hasOpacity = false,
        swatchFunc = function()
            ns.Tags:SetColor(tagID, ns.Tags.ColorHex(ColorPickerFrame:GetColorRGB()))
        end,
        cancelFunc = function(previous)
            ns.Tags:SetColor(tagID, ns.Tags.ColorHex(previous.r, previous.g, previous.b))
        end,
    })
end

-- Always asks first; says how many items lose the tag.
local function deleteTag(tagID)
    local tag = ns.Tags:Get(tagID)
    if not tag then return end
    local count = ns.Tags:ItemCount(tagID)
    local loss = count == 0 and "" or count == 1 and "\n1 item loses it." or ("\n%d items lose it."):format(count)
    StaticPopup_Show("ITEMTAGS_DELETE", tag.name, loss, tagID)
end

local function buildRow(row)
    row.Swatch = CreateFrame("Button", nil, row)
    row.Swatch:SetSize(18, 18)
    row.Swatch:SetPoint("LEFT", 4, 0)
    local swatchEdge = row.Swatch:CreateTexture(nil, "BACKGROUND")
    swatchEdge:SetAllPoints()
    swatchEdge:SetColorTexture(0, 0, 0, 1)
    row.Swatch.Color = row.Swatch:CreateTexture(nil, "ARTWORK")
    row.Swatch.Color:SetPoint("TOPLEFT", 1, -1)
    row.Swatch.Color:SetPoint("BOTTOMRIGHT", -1, 1)
    row.Swatch:SetScript("OnClick", function() pickColor(row.tagID) end)

    row.Delete = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.Delete:SetSize(64, ROW_HEIGHT - 4)
    row.Delete:SetPoint("RIGHT", -2, 0)
    row.Delete:SetText("Delete")
    row.Delete:SetScript("OnClick", function() deleteTag(row.tagID) end)

    row.Count = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Count:SetPoint("RIGHT", row.Delete, "LEFT", -8, 0)
    row.Count:SetWidth(70)
    row.Count:SetJustifyH("RIGHT")

    row.Name = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    row.Name:SetAutoFocus(false)
    row.Name:SetHeight(20)
    row.Name:SetMaxLetters(40)
    row.Name:SetPoint("LEFT", row.Swatch, "RIGHT", 12, 0)
    row.Name:SetPoint("RIGHT", row.Count, "LEFT", -8, 0)
    -- Rows are reused for other tags on every redraw, so the box remembers which tag it
    -- is editing from the moment it gets focus, and saves to that one.
    local function save(box)
        local tagID = box.editingTagID or row.tagID
        box.editingTagID = nil
        if not ns.Tags:Rename(tagID, box:GetText()) then
            local tag = ns.Tags:Get(row.tagID)
            box:SetText(tag and tag.name or "")
        end
    end
    row.Name:SetScript("OnEditFocusGained", function(box) box.editingTagID = row.tagID end)
    row.Name:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
    row.Name:SetScript("OnEditFocusLost", save)
    row.Name:SetScript("OnEscapePressed", function(box)
        box.editingTagID = nil -- nothing to save
        local tag = ns.Tags:Get(row.tagID)
        box:SetText(tag and tag.name or "")
        box:ClearFocus()
    end)
end

local function initRow(row, tag)
    if not row.Name then buildRow(row) end
    -- A box still editing another tag saves that edit before taking this tag.
    if row.Name:HasFocus() and row.Name.editingTagID ~= tag.id then row.Name:ClearFocus() end
    row.tagID = tag.id
    local r, g, b = ns.ParseColor(tag.color)
    row.Swatch.Color:SetColorTexture(r or 1, g or 1, b or 1, 1)
    if not row.Name:HasFocus() then row.Name:SetText(tag.name) end
    local count = ns.Tags:ItemCount(tag.id)
    row.Count:SetText(count == 1 and "1 item" or (count .. " items"))
    if focusTagID == tag.id then
        focusTagID = nil
        row.Name:SetFocus()
        row.Name:HighlightText()
    end
end

local function create()
    frame = CreateFrame("Frame", "ItemTagsConfigFrame", UIParent, "ButtonFrameTemplate")
    frame:Hide()
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_HideButtonBar(frame)
    frame:SetTitle("ItemTags")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    table.insert(UISpecialFrames, "ItemTagsConfigFrame") -- Esc closes it

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -30)
    frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 40)

    scrollBox = CreateFrame("Frame", nil, frame.Inset, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", 4, -4)
    scrollBox:SetPoint("BOTTOMRIGHT", -22, 4)
    local scrollBar = CreateFrame("EventFrame", nil, frame.Inset, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 6, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 6, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(ROW_HEIGHT)
    view:SetElementInitializer("Frame", initRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

    frame.Empty = frame.Inset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.Empty:SetPoint("CENTER")
    frame.Empty:SetText("No tags. Add one below.")

    local add = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    add:SetSize(100, 24)
    add:SetPoint("BOTTOMLEFT", 10, 10)
    add:SetText("Add tag")
    add:SetScript("OnClick", function()
        focusTagID = ns.Tags:Add("New tag", ns.Tags:NextColor())
        redraw()
        scrollBox:ScrollToEnd()
    end)

    local hint = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("LEFT", add, "RIGHT", 10, 0)
    hint:SetPoint("RIGHT", frame, "RIGHT", -10, 0)
    hint:SetJustifyH("LEFT")
    hint:SetText("Click a colour to change it.")

    -- Scripts last: everything they use exists now.
    frame:SetScript("OnShow", redraw)
end

local refreshing = false

function Config:Refresh()
    -- A name box losing focus mid-redraw saves its edit, which asks for another redraw.
    if refreshing or not (frame and frame:IsShown()) then return end
    refreshing = true
    local list = ns.Tags:List()
    local copy = {}
    for i, t in ipairs(list) do copy[i] = t end
    scrollBox:SetDataProvider(CreateDataProvider(copy), ScrollBoxConstants.RetainScrollPosition)
    frame.Empty:SetShown(#list == 0)
    refreshing = false
end

function Config:Open()
    if not frame then create() end
    frame:Show()
    redraw()
end

function Config:Toggle()
    if not frame then create() end
    frame:SetShown(not frame:IsShown())
end

ns.OnLoaded(function() ns.Tags:OnChange(redraw) end)
