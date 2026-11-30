-- The cursor picker (/enemycursor): every cursor in ns.CURSORS as a button showing
-- its image (or its name when no image is known). Clicking one makes it the cursor
-- shown over enemy-faction players. "Your image" uses the path typed in the box
-- under the grid.
local _, ns = ...
local Picker = {}
ns.Picker = Picker

local COLUMNS, SIZE, GAP, PAD = 14, 40, 4, 14
local TOP, BOTTOM = 32, 64 -- title bar; the path box and hint line under the grid
local frame, pathBox
local buttons = {}

function Picker.Redraw()
    if not frame then return end
    for _, b in ipairs(buttons) do
        b.selected:SetShown(b.cursor.key == ns.settings.cursor)
        if b.cursor.custom then
            local path = ns.CustomPath()
            b.icon:SetTexture(path)
            b.icon:SetShown(path ~= nil)
            b.text:SetShown(path == nil)
        end
    end
    if not pathBox:HasFocus() then pathBox:SetText(ns.settings.customPath or "") end
end

local function newButton(index, cursor)
    local b = CreateFrame("Button", nil, frame)
    b:SetSize(SIZE, SIZE)
    local col, row = (index - 1) % COLUMNS, math.floor((index - 1) / COLUMNS)
    b:SetPoint("TOPLEFT", PAD + col * (SIZE + GAP), -(TOP + row * (SIZE + GAP)))
    b.cursor = cursor
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.4)
    b.selected = b:CreateTexture(nil, "BORDER")
    b.selected:SetAllPoints()
    b.selected:SetColorTexture(1, 0.82, 0, 0.45)
    if cursor.texture or cursor.custom then
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(SIZE - 8, SIZE - 8)
        b.icon:SetPoint("CENTER")
        b.icon:SetTexture(cursor.texture)
    end
    if not cursor.texture then
        b.text = b:CreateFontString(nil, "ARTWORK", "GameFontNormalTiny")
        b.text:SetPoint("TOPLEFT", 2, -2)
        b.text:SetPoint("BOTTOMRIGHT", -2, 2)
        b.text:SetText(cursor.label)
    end
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.cursor.label)
        if self.cursor.custom then
            GameTooltip:AddLine("The image at the path below, e.g. a 32x32 or 64x64 .tga in the addon's folder.", 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        ns.settings.cursor = self.cursor.mode
        Picker.Redraw()
        ns.Swap.Refresh()
    end)
    return b
end

local function create()
    local shown = {}
    for _, cursor in ipairs(ns.CURSORS) do
        if ns.Available(cursor) then table.insert(shown, cursor) end
    end
    local rows = math.ceil(#shown / COLUMNS)
    frame = CreateFrame("Frame", "EnemyCursorPicker", UIParent, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_HideButtonBar(frame)
    frame:SetTitle("EnemyCursor")
    frame:SetSize(2 * PAD + COLUMNS * SIZE + (COLUMNS - 1) * GAP + 4,
        TOP + rows * SIZE + (rows - 1) * GAP + BOTTOM)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG") -- in front of the Settings panel it can be opened from
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:Hide()
    table.insert(UISpecialFrames, "EnemyCursorPicker") -- Esc closes it

    local label = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    label:SetPoint("BOTTOMLEFT", PAD, 40)
    label:SetText("Your image:")
    pathBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    pathBox:SetAutoFocus(false)
    pathBox:SetHeight(20)
    pathBox:SetPoint("LEFT", label, "RIGHT", 10, 0)
    pathBox:SetPoint("RIGHT", frame, "RIGHT", -PAD, 0)

    for i, cursor in ipairs(shown) do buttons[i] = newButton(i, cursor) end
    local hint = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("BOTTOM", 0, 12)
    hint:SetText("Shown over enemy-faction players. Enter in the box uses your image.")

    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetScript("OnShow", Picker.Redraw)
    -- Enter saves the path and picks "Your image"; Esc puts the saved path back.
    pathBox:SetScript("OnEnterPressed", function(self)
        ns.settings.customPath = self:GetText()
        ns.settings.cursor = "custom"
        self:ClearFocus()
        Picker.Redraw()
        ns.Swap.Refresh()
    end)
    pathBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        Picker.Redraw()
    end)
end

function Picker.Show()
    if not frame then create() end
    frame:Show() -- OnShow redraws
    frame:Raise()
end

function Picker.Toggle()
    if frame and frame:IsShown() then frame:Hide() else Picker.Show() end
end
