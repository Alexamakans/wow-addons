-- The notes window: one multi-line text field filling a movable, resizable window,
-- with tabs below it for the account-wide note and the character notes. The Character
-- tab opens on this character's note; a dropdown above the text picks another's.
-- Every change is kept as you type; the game writes it to disk on logout or /reload.
-- Click anywhere in the field to type; Esc stops typing, a second Esc closes the window.
local _, ns = ...
local Window = {}
ns.Window = Window

local MIN_WIDTH, MIN_HEIGHT = 200, 150
local TABS = { { key = "account", label = "Account" }, { key = "character", label = "Character" } }

local frame, editor, picker
local viewing -- the character whose note the Character tab shows (a Store key)

local function showNote()
    local data = ns.data
    if ns.settings.tab == "account" then
        picker:Hide()
        editor:SetPoint("TOPLEFT", 8, -6)
        editor:SetText(data.text)
        frame:SetTitle("Notes")
    else
        viewing = viewing or ns.Me()
        picker:Show()
        picker:GenerateMenu()
        editor:SetPoint("TOPLEFT", 8, -36)
        editor:SetText(ns.Store.Character(data, viewing))
        frame:SetTitle("Notes: " .. (ns.Store.Split(viewing)))
    end
end

-- Shows the note of the tab (1 or 2), and remembers the choice.
local function selectTab(id)
    ns.settings.tab = TABS[id].key
    PanelTemplates_SetTab(frame, id)
    showNote()
end

local function saveLayout()
    local s = ns.settings
    local point, _, _, x, y = frame:GetPoint()
    s.windowPoint, s.windowX, s.windowY = point, x, y
    s.windowWidth, s.windowHeight = frame:GetSize()
end

local function create()
    local s = ns.settings
    frame = CreateFrame("Frame", "NotesFrame", UIParent, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_HideButtonBar(frame)
    frame:SetTitle("Notes")
    frame:SetSize(s.windowWidth, s.windowHeight)
    frame:SetPoint(s.windowPoint, UIParent, s.windowPoint, s.windowX, s.windowY)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        saveLayout()
    end)
    -- Closing with the X while typing must give the keyboard back. (The Hide just below
    -- runs this before the editor exists.)
    frame:SetScript("OnHide", function() if editor then editor:ClearFocus() end end)
    frame:Hide()
    table.insert(UISpecialFrames, "NotesFrame") -- Esc closes it (when not typing)

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -26)
    frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 20)

    editor = CreateFrame("Frame", nil, frame.Inset, "ScrollingEditBoxTemplate")
    editor:SetPoint("TOPLEFT", 8, -6)
    editor:SetPoint("BOTTOMRIGHT", -24, 6)
    -- Switching tabs sets the text too, but not as typing, so it isn't saved back.
    editor:RegisterCallback("OnTextChanged", function(_, editBox, userChanged)
        if not userChanged then return end
        if ns.settings.tab == "account" then
            ns.data.text = editBox:GetText()
        else
            ns.Store.SetCharacter(ns.data, viewing, editBox:GetText())
        end
    end, frame)

    -- Whose character note to show: this character first, then everyone with a note.
    picker = CreateFrame("DropdownButton", nil, frame.Inset, "WowStyle1DropdownTemplate")
    picker:SetPoint("TOPLEFT", 6, -6)
    picker:SetWidth(200)
    picker:SetupMenu(function(_, root)
        for _, c in ipairs(ns.Store.List(ns.data, ns.Me())) do
            root:CreateRadio(c.label, function(key) return key == viewing end, function(key)
                viewing = key
                showNote()
                editor:SetFocus()
            end, c.key)
        end
    end)

    local scrollBar = CreateFrame("EventFrame", nil, frame.Inset, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", editor, "TOPRIGHT", 6, 0)
    scrollBar:SetPoint("BOTTOMLEFT", editor, "BOTTOMRIGHT", 6, 0)
    ScrollUtil.RegisterScrollBoxWithScrollBar(editor:GetScrollBox(), scrollBar)

    local grip = CreateFrame("Button", nil, frame, "PanelResizeButtonTemplate")
    grip:SetPoint("BOTTOMRIGHT", -4, 4)
    grip:Init(frame, MIN_WIDTH, MIN_HEIGHT)
    grip.resizeStoppedCallback = saveLayout

    local selected, first = 1, nil
    for id, t in ipairs(TABS) do
        local tab = CreateFrame("Button", "NotesFrameTab" .. id, frame, "PanelTabButtonTemplate")
        tab:SetID(id)
        tab:SetText(t.label)
        tab:SetScript("OnClick", function()
            selectTab(id)
            editor:SetFocus()
        end)
        if t.key == ns.settings.tab then selected = id end
        first = first or tab
    end
    first:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 12, 2)
    PanelTemplates_SetNumTabs(frame, #TABS)
    selectTab(selected)
end

function Window:Toggle()
    if not frame then create() end
    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
        editor:SetFocus()
    end
end

-- Opens the window on a note: "account", or "character" for this character's.
function Window:Open(key)
    if not frame then create() end
    if key == "character" then viewing = ns.Me() end
    for id, t in ipairs(TABS) do
        if t.key == key then selectTab(id) end
    end
    frame:Show()
    editor:SetFocus()
end
