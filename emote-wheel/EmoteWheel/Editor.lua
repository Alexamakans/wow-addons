-- The wheel editor (/emotewheel): a tab per wheel, below the window. The selected wheel's
-- slices on the left (in wheel order, top then clockwise), every emote on the right, and
-- its key at the bottom. Click an emote to add it; Add line (or a line on the left) opens
-- the line form in place of the emote list.
local _, ns = ...
local Editor = {}
ns.Editor = Editor

local WIDTH, HEIGHT = 600, 480
local ROW_HEIGHT = 22
local TOP = 78 -- the lists start this far down
local MAX_TEXT = 255
local MAX_NAME = 24
local GREY = "|cff808080%s|r"
local TABS_WIDTH = 120 -- longest a wheel's tab gets; its name is cut short past that

local frame, searchBox, scrollBox, rows, tabs, form
local selected -- the slot of the wheel shown
local editSlot, editIndex, editKind -- the line form's wheel, line (nil: a new one) and kind

local SLASH = {}
for _, c in ipairs(ns.Slices.CHAT) do SLASH[c[1]] = c[2] end

local function wheel()
    return selected and ns.Data.Get(selected)
end

local function slices()
    local w = wheel()
    return w and w.slices or {}
end

local function isChosen(token)
    for _, slice in ipairs(slices()) do
        if slice.emote == token then return true end
    end
    return false
end

local function tags(e)
    local t = {}
    if e.animated then t[#t + 1] = "animation" end
    if e.speech then t[#t + 1] = "voice" end
    return #t > 0 and GREY:format(table.concat(t, ", ")) or ""
end

local function tooltip(owner, title, text)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
    GameTooltip:Show()
end

local function iconButton(parent, texture, tip, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(18, 18)
    b:SetNormalTexture(texture)
    b:SetHighlightTexture(texture, "ADD")
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self) tooltip(self, tip) end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    return b
end

local function button(parent, text, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    return b
end

-- Line form -----------------------------------------------------------------------

-- Hides the form and lets go of its boxes' focus: a hidden box keeping it would take
-- the keys and stop KeyGuard lifting the plain key.
local function hideForm()
    editSlot, editIndex = nil, nil
    form.Name:ClearFocus()
    form.Text:ClearFocus()
    form:Hide()
end

local function closeForm()
    if not form:IsShown() then return end
    hideForm()
    Editor:Refresh()
end

-- The text as it would be saved: one line, trimmed, at most 255 characters; nil if empty.
local function formText()
    return ns.Slices.Clean((form.Text:GetText() or ""):gsub("%s*[\r\n]+%s*", " "))
end

local function updateSave()
    local full = not editIndex and #slices() >= ns.MAX_EMOTES
    form.Save:SetEnabled(formText() ~= nil and not full)
    form.Full:SetShown(full)
end

local function setKind(kind)
    editKind = kind
    for _, check in ipairs(form.Kinds) do check:SetChecked(check.kind == kind) end
end

-- Opens the form on the selected wheel's line at index, or for a new line.
local function openForm(index)
    local slice = index and slices()[index] or {}
    editSlot, editIndex = selected, index
    setKind(slice.chat or "EMOTE")
    form.Name:SetText(slice.name or "")
    form.Text:SetText(slice.text or "")
    form.Title:SetText(index and "Edit line" or "New line")
    form:Show()
    Editor:Refresh()
    form.Text:SetFocus()
end

local function saveForm()
    local text, w = formText(), wheel()
    if not (text and w and editSlot == selected) then return end
    local name = form.Name:GetText():match("^%s*(.-)%s*$")
    local slice = { chat = editKind, text = text, name = name ~= "" and name or nil }
    if editIndex then
        w.slices[editIndex] = slice
    elseif #w.slices < ns.MAX_EMOTES then
        w.slices[#w.slices + 1] = slice
    else
        return
    end
    closeForm()
end

local function createForm(parent)
    form = CreateFrame("Frame", nil, parent)
    form:Hide()

    form.Title = form:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    form.Title:SetPoint("TOPLEFT", 4, -4)

    -- Kind: /e, /say or /yell, one at a time.
    local kindLabel = form:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    kindLabel:SetPoint("TOPLEFT", form.Title, "BOTTOMLEFT", 0, -12)
    kindLabel:SetText("Kind:")
    form.Kinds = {}
    local prev = kindLabel
    for _, c in ipairs(ns.Slices.CHAT) do
        local check = CreateFrame("CheckButton", nil, form, "UICheckButtonTemplate")
        check:SetSize(24, 24)
        check:SetPoint("LEFT", prev, "RIGHT", prev == kindLabel and 8 or 4, 0)
        check.kind = c[1]
        check.Text:SetText(c[2])
        check:SetScript("OnClick", function(self) setKind(self.kind) end)
        form.Kinds[#form.Kinds + 1] = check
        prev = check.Text
    end

    -- Name: optional, shown on the wheel instead of the start of the text.
    local nameLabel = form:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    nameLabel:SetPoint("TOPLEFT", kindLabel, "BOTTOMLEFT", 0, -16)
    nameLabel:SetText("Name:")
    form.Name = CreateFrame("EditBox", nil, form, "InputBoxTemplate")
    form.Name:SetSize(170, 20)
    form.Name:SetPoint("LEFT", nameLabel, "RIGHT", 12, 0)
    form.Name:SetAutoFocus(false)
    form.Name:SetMaxLetters(MAX_NAME)
    form.Name:SetScript("OnEscapePressed", closeForm)
    form.Name:SetScript("OnEnterPressed", function() form.Text:SetFocus() end)
    form.Name:SetScript("OnTabPressed", function() form.Text:SetFocus() end)
    local nameHint = form:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    nameHint:SetPoint("LEFT", form.Name, "RIGHT", 8, 0)
    nameHint:SetText("optional, for the wheel")

    -- Text: the line itself, with room to type.
    local textLabel = form:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    textLabel:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", 0, -16)
    textLabel:SetText("Text:")
    local box = CreateFrame("Frame", nil, form, "InsetFrameTemplate")
    box:SetPoint("TOPLEFT", textLabel, "BOTTOMLEFT", 0, -6)
    box:SetPoint("BOTTOMRIGHT", form, "BOTTOMRIGHT", -4, 38)
    form.Text = CreateFrame("Frame", nil, box, "ScrollingEditBoxTemplate")
    form.Text:SetPoint("TOPLEFT", 6, -6)
    form.Text:SetPoint("BOTTOMRIGHT", -6, 6)
    form.Text:GetEditBox():SetMaxLetters(MAX_TEXT)
    -- Clicking anywhere in the box types, not only on the text.
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() form.Text:SetFocus() end)

    form.Cancel = button(form, "Cancel", 80)
    form.Cancel:SetPoint("BOTTOMRIGHT", -4, 8)
    form.Cancel:SetScript("OnClick", closeForm)
    form.Save = button(form, "Save", 80)
    form.Save:SetPoint("RIGHT", form.Cancel, "LEFT", -4, 0)
    form.Save:SetScript("OnClick", saveForm)
    form.Full = form:CreateFontString(nil, "ARTWORK", "GameFontRedSmall")
    form.Full:SetPoint("RIGHT", form.Save, "LEFT", -8, 0)
    form.Full:SetText(("The wheel is full (%d)."):format(ns.MAX_EMOTES))
    form.Full:Hide()

    form.Text:RegisterCallback("OnTextChanged", updateSave, form)
    -- Enter saves (when Save could) instead of the template's default new line.
    form.Text:UnregisterEventsByEventTable({ OnEnterPressed = true })
    form.Text:RegisterCallback("OnEnterPressed", function()
        if form.Save:IsEnabled() then saveForm() end
    end, form)
    form.Text:RegisterCallback("OnEscapePressed", closeForm, form)
end

-- The wheel's slices (left) ---------------------------------------------------------

local function move(i, by)
    local list = slices()
    local j = i + by
    if j < 1 or j > #list then return end
    list[i], list[j] = list[j], list[i]
    if editIndex == i then editIndex = j elseif editIndex == j then editIndex = i end
    Editor:Refresh()
end

local function remove(i)
    table.remove(slices(), i)
    if editIndex == i then
        closeForm()
    elseif editIndex and editIndex > i then
        editIndex = editIndex - 1
    end
    Editor:Refresh()
end

local function add(token)
    local list = slices()
    if #list >= ns.MAX_EMOTES or isChosen(token) then return end
    list[#list + 1] = { emote = token }
    Editor:Refresh()
end

-- One of the 16 rows on the left. A line's row opens it in the form when clicked.
local function createRow(parent, i)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(200, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 6, -6 - (i - 1) * ROW_HEIGHT)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.Index = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    row.Index:SetPoint("LEFT", 2, 0)
    row.Index:SetWidth(18)
    row.Index:SetJustifyH("RIGHT")
    row.Index:SetText(i)
    row.Remove = iconButton(row, "Interface\\Buttons\\UI-GroupLoot-Pass-Up", "Remove", function() remove(i) end)
    row.Remove:SetPoint("RIGHT", -2, 0)
    row.Down = iconButton(row, "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up", "Move later", function() move(i, 1) end)
    row.Down:SetPoint("RIGHT", row.Remove, "LEFT", -2, 0)
    row.Up = iconButton(row, "Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-Up", "Move earlier", function() move(i, -1) end)
    row.Up:SetPoint("RIGHT", row.Down, "LEFT", -2, 0)
    row.Text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.Text:SetPoint("LEFT", row.Index, "RIGHT", 6, 0)
    row.Text:SetPoint("RIGHT", row.Up, "LEFT", -4, 0)
    row.Text:SetJustifyH("LEFT")
    row.Text:SetWordWrap(false)
    row:SetScript("OnClick", function(self)
        if self.line then openForm(i) end
    end)
    row:SetScript("OnEnter", function(self)
        local slice = self.line and slices()[i]
        if not slice then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(slice.name or SLASH[slice.chat] or "")
        GameTooltip:AddLine(ns.Slices.FullText(slice), 1, 1, 1, true)
        GameTooltip:AddLine("Click to edit.", 0, 1, 0)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

-- Every emote (right) ------------------------------------------------------------------

local function initAllRow(b, e)
    if not b.Text then
        b.Text = b:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        b.Text:SetPoint("LEFT", 6, 0)
        b.Tags = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        b.Tags:SetPoint("RIGHT", -6, 0)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    end
    local on = isChosen(e.token)
    b.Text:SetText(on and GREY:format(e.label) or e.label)
    b.Tags:SetText(tags(e))
    b:SetScript("OnClick", function() add(e.token) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("/" .. e.label:lower())
        if on then
            GameTooltip:AddLine("Already on the wheel.", 0.6, 0.6, 0.6)
        elseif #slices() >= ns.MAX_EMOTES then
            GameTooltip:AddLine(("The wheel is full (%d)."):format(ns.MAX_EMOTES), 1, 0.3, 0.3)
        else
            GameTooltip:AddLine("Click to add it to the wheel.", 0, 1, 0)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
end

-- Popups ---------------------------------------------------------------------------

local function editBoxOf(dialog)
    return (dialog.GetEditBox and dialog:GetEditBox()) or dialog.EditBox or dialog.editBox
end

local function rename(dialog, slot)
    local box = editBoxOf(dialog)
    if not (slot and box) then return end
    if not ns.Data.Rename(slot, box:GetText() or "") then
        UIErrorsFrame:AddMessage(("EmoteWheel: a wheel's name is 1 to %d characters."):format(MAX_NAME), 1, 0.1, 0.1)
    end
    Editor:Refresh()
end

local function registerPopups()
    StaticPopupDialogs["EMOTEWHEEL_RENAME"] = {
        text = "Rename the wheel %s",
        button1 = ACCEPT,
        button2 = CANCEL,
        hasEditBox = 1,
        maxLetters = MAX_NAME,
        OnShow = function(dialog, slot)
            local box, w = editBoxOf(dialog), ns.Data.Get(slot)
            if box then
                box:SetText(w and w.name or "")
                box:HighlightText()
                box:SetFocus()
            end
        end,
        OnAccept = function(dialog, slot) rename(dialog, slot) end,
        EditBoxOnEnterPressed = function(box)
            local dialog = box:GetParent()
            rename(dialog, dialog.data)
            dialog:Hide()
        end,
        EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
    StaticPopupDialogs["EMOTEWHEEL_DELETE"] = {
        text = "Delete the wheel %s? Its key stays bound to an empty slot.",
        button1 = YES,
        button2 = NO,
        OnAccept = function(_, slot)
            ns.Data.Delete(slot)
            Editor:Refresh()
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
end

-- Esc ------------------------------------------------------------------------------

-- Esc with the line form open closes the form, not the window. The window hears every key
-- while it's open and passes all of them on to the game except that Esc (as KillOnSight's
-- window does with Tab). Changing whether keys pass on is restricted in combat, so there
-- Esc closes the window as usual, and keys are always passed on again on key up and when
-- combat starts. A focused text box gets Esc first and closes the form itself.
local function passKeys(on)
    if InCombatLockdown() then return end
    pcall(frame.SetPropagateKeyboardInput, frame, on)
end

local keysReady = false
local function listenForEscape()
    if keysReady or InCombatLockdown() then return end
    pcall(frame.SetPropagateKeyboardInput, frame, true)
    if not frame:GetPropagateKeyboardInput() then return end -- never risk eating keys
    frame:SetScript("OnKeyDown", function(_, key)
        if key == "ESCAPE" and form:IsShown() and not InCombatLockdown() then
            passKeys(false)
            closeForm()
        else
            passKeys(true)
        end
    end)
    frame:SetScript("OnKeyUp", function() passKeys(true) end)
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:SetScript("OnEvent", function() passKeys(true) end)
    pcall(frame.EnableKeyboard, frame, true)
    keysReady = true
end

-- Window -----------------------------------------------------------------------------

local function savePosition()
    local point, _, _, x, y = frame:GetPoint()
    ns.data.editorPoint = { point, x, y }
end

local function selectWheel(slot)
    if slot ~= selected and form then closeForm() end
    selected = slot
    Editor:Refresh()
end

local function createTabs()
    tabs = {}
    for i = 1, ns.MAX_WHEELS do
        local tab = CreateFrame("Button", "EmoteWheelEditorTab" .. i, frame, "PanelTabButtonTemplate")
        tab:SetScript("OnClick", function(self) selectWheel(self.slot) end)
        tabs[i] = tab
    end
    tabs.add = CreateFrame("Button", "EmoteWheelEditorAddTab", frame, "PanelTabButtonTemplate")
    tabs.add:SetText("+")
    tabs.add:SetScript("OnClick", function()
        local n = ns.Data.Add()
        if n then selectWheel(n) end
    end)
    tabs.add:SetScript("OnEnter", function(self)
        tooltip(self, "Add a wheel", ("Up to %d wheels, each on its own key."):format(ns.MAX_WHEELS))
    end)
    tabs.add:SetScript("OnLeave", GameTooltip_Hide)
end

local function create()
    registerPopups()
    frame = CreateFrame("Frame", "EmoteWheelEditor", UIParent, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_HideButtonBar(frame)
    frame:SetTitle("EmoteWheel")
    frame:SetSize(WIDTH, HEIGHT)
    frame.maxTabWidth = TABS_WIDTH -- the tabs' own resize on show reads it
    local p = ns.data.editorPoint
    if p then frame:SetPoint(p[1], UIParent, p[1], p[2], p[3]) else frame:SetPoint("CENTER") end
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
    frame:Hide()
    table.insert(UISpecialFrames, "EmoteWheelEditor") -- Esc closes it

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -TOP)
    frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 28)

    createTabs()

    -- Top: the selected wheel's name, Rename and Delete; per-character wheels.
    frame.Name = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    frame.Name:SetPoint("TOPLEFT", 16, -32)
    frame.Rename = button(frame, "Rename", 70)
    frame.Rename:SetPoint("LEFT", frame.Name, "RIGHT", 10, 0)
    frame.Rename:SetScript("OnClick", function()
        local w = wheel()
        if w then StaticPopup_Show("EMOTEWHEEL_RENAME", w.name, nil, selected) end
    end)
    frame.Delete = button(frame, "Delete", 70)
    frame.Delete:SetPoint("LEFT", frame.Rename, "RIGHT", 4, 0)
    frame.Delete:SetScript("OnClick", function()
        local w = wheel()
        if w then StaticPopup_Show("EMOTEWHEEL_DELETE", w.name, nil, selected) end
    end)

    local own = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    frame.Own = own
    own:SetSize(24, 24)
    own.label = own:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    own.label:SetText("Character-specific wheels")
    own.label:SetPoint("RIGHT", own, "LEFT", -2, 0)
    own:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -28)
    local labelW = tonumber(own.label:GetStringWidth()) or 140
    own:SetHitRectInsets(-(labelW + 4), 0, 0, 0) -- the label clicks too
    own:SetScript("OnClick", function(self)
        ns.Data.SetCharacterSpecific(self:GetChecked() and true or false)
        closeForm()
        Editor:Refresh()
    end)
    own:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Character-specific wheels")
        GameTooltip:AddLine(("Give %s their own wheels. Starts as a copy of your account's wheels.")
            :format(ns.PlayerFullName() or "this character"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    own:SetScript("OnLeave", GameTooltip_Hide)

    frame.NoWheels = frame.Inset:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    frame.NoWheels:SetPoint("CENTER")
    frame.NoWheels:SetText("No wheels yet. Click + to add one.")

    -- Left: the selected wheel's slices.
    frame.ListHeader = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    frame.ListHeader:SetPoint("TOPLEFT", 16, -60)
    local left = CreateFrame("Frame", nil, frame.Inset)
    frame.Left = left
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(214)
    rows = {}
    for i = 1, ns.MAX_EMOTES do rows[i] = createRow(left, i) end
    frame.Empty = left:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    frame.Empty:SetPoint("TOP", 0, -20)
    frame.Empty:SetWidth(190)
    frame.Empty:SetText("Nothing on this wheel yet. Click an emote on the right, or Add line.")
    local divider = left:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(1, 1, 1, 0.15)
    divider:SetWidth(1)
    divider:SetPoint("TOPRIGHT", 0, -4)
    divider:SetPoint("BOTTOMRIGHT", 0, 4)

    -- Right: every emote, or the line form.
    frame.AddLine = button(frame, "Add line", 90)
    frame.AddLine:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -55)
    frame.AddLine:SetScript("OnClick", function() openForm(nil) end)
    frame.AddLine:SetScript("OnEnter", function(self)
        tooltip(self, "Add line", "A line of your own on the wheel: an /e emote, /say or /yell.")
    end)
    frame.AddLine:SetScript("OnLeave", GameTooltip_Hide)
    searchBox = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
    searchBox:SetHeight(20)
    searchBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 236, -56)
    searchBox:SetPoint("RIGHT", frame.AddLine, "LEFT", -8, 0)
    searchBox:SetAutoFocus(false)
    searchBox:HookScript("OnTextChanged", function() Editor:Refresh() end)

    local list = CreateFrame("Frame", nil, frame.Inset)
    frame.List = list
    list:SetPoint("TOPLEFT", left, "TOPRIGHT", 6, -4)
    list:SetPoint("BOTTOMRIGHT", -4, 4)
    scrollBox = CreateFrame("Frame", nil, list, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT")
    scrollBox:SetPoint("BOTTOMRIGHT", -18, 0)
    local scrollBar = CreateFrame("EventFrame", nil, list, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 6, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 6, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(ROW_HEIGHT)
    view:SetElementInitializer("Button", initAllRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

    createForm(frame.Inset)
    form:SetPoint("TOPLEFT", left, "TOPRIGHT", 6, -4)
    form:SetPoint("BOTTOMRIGHT", -4, 4)

    -- Bottom: the wheel's key, and guarding the plain key's action while the wheel's
    -- modifiers are held, or stopping (KeyGuard.lua).
    frame.Footer = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.Footer:SetPoint("BOTTOMLEFT", 12, 9)
    frame.Footer:SetJustifyH("LEFT")
    frame.Footer:SetWordWrap(false)
    frame.KeyFix = button(frame, "Fix", 70)
    frame.KeyFix:SetHeight(20)
    frame.KeyFix:SetPoint("BOTTOMRIGHT", -8, 4)
    frame.KeyFix:SetScript("OnClick", function(self)
        local KG, ok, shared = ns.KeyGuard, true, false
        if self.undo then ok, shared = KG.Undo(selected) else ok = KG.Fix(selected) end
        if not ok then
            UIErrorsFrame:AddMessage("EmoteWheel: can't change key bindings in combat.", 1, 0.1, 0.1)
        elseif shared then
            UIErrorsFrame:AddMessage("EmoteWheel: still on: another wheel uses this key.", 1, 0.1, 0.1)
        end
        Editor:Refresh()
    end)
    frame.KeyFix:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.undo and "Undo" or "Fix")
        GameTooltip:AddLine(self.tooltip, 1, 1, 1, true)
        if self.shared then GameTooltip:AddLine("Still on: another wheel uses this key.", 1, 0.3, 0.3, true) end
        GameTooltip:Show()
    end)
    frame.KeyFix:SetScript("OnLeave", GameTooltip_Hide)

    frame:SetScript("OnShow", function()
        listenForEscape()
        Editor:Refresh()
    end)
    frame:SetScript("OnHide", closeForm)
end

-- Refresh ----------------------------------------------------------------------------

local function refreshTabs(wheels)
    local shown, at = {}, nil
    for slot = 1, ns.MAX_WHEELS do
        local w = wheels[slot]
        if w then
            local tab = tabs[#shown + 1]
            tab.slot = slot
            tab:SetText(w.name)
            shown[#shown + 1] = tab
            if slot == selected then at = #shown end
        end
    end
    for i, tab in ipairs(tabs) do
        tab:SetShown(i <= #shown)
        if i <= #shown then
            tab:ClearAllPoints()
            if i == 1 then
                tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 12, 2)
            else
                tab:SetPoint("TOPLEFT", tabs[i - 1], "TOPRIGHT", 3, 0)
            end
            PanelTemplates_TabResize(tab, 0, nil, nil, TABS_WIDTH)
        end
    end
    frame.Tabs = shown
    PanelTemplates_SetNumTabs(frame, #shown)
    if at then PanelTemplates_SetTab(frame, at) end

    local add = tabs.add
    add:SetShown(#shown < ns.MAX_WHEELS)
    add:ClearAllPoints()
    if #shown > 0 then
        add:SetPoint("TOPLEFT", shown[#shown], "TOPRIGHT", 3, 0)
    else
        add:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 12, 2)
    end
    PanelTemplates_TabResize(add, 0)
    PanelTemplates_DeselectTab(add)
end

-- The key of wheel `selected` on the plain key `base`, as shown, else its first key.
local function keyOn(base)
    local KG, keys = ns.KeyGuard, ns.KeyGuard.Keys(selected)
    for _, key in ipairs(keys) do
        if base and KG.Split(key) == base then return KG.KeyText(key) end
    end
    return keys[1] and KG.KeyText(keys[1])
end

-- Whether another wheel has a modified key on the plain key `base` (Undo leaves it then).
local function sharedKey(base)
    local KG = ns.KeyGuard
    for n = 1, ns.MAX_WHEELS do
        if n ~= selected then
            for _, key in ipairs(KG.Keys(n)) do
                if KG.Split(key) == base then return true end
            end
        end
    end
    return false
end

local function refreshFooter(w)
    local KG, fix = ns.KeyGuard, frame.KeyFix
    local key = keyOn(nil)
    local text = key and ("Hold |cffffd100%s|r for this wheel."):format(key)
        or ("No key yet: bind |cffffd100Emote wheel: %s|r in Options > Keybindings > EmoteWheel."):format(w.name)
    local base, _, label = KG.Conflict(selected)
    local guarded, plain = KG.Guarded(selected)
    fix:Hide()
    fix.shared = false
    if base then
        key = keyOn(base)
        text = ("|cffff5050%s also does %s (%s).|r"):format(key, label, KG.KeyText(base))
        fix.undo = false
        fix:SetText("Fix")
        fix.tooltip = ("The game does %s whenever %s is pressed, even with a modifier held. "
            .. "Fix takes %s off %s for as long as the wheel's modifiers are held, so %s only "
            .. "opens the wheel. Your key bindings aren't changed. In combat key bindings can't "
            .. "change, so there %s does both."):format(label, KG.KeyText(base), label,
            KG.KeyText(base), key, key)
        fix:Show()
    elseif guarded then
        local name = _G["BINDING_NAME_" .. guarded] or guarded
        text = ("%s: wheel. %s: %s."):format(keyOn(plain), KG.KeyText(plain), name)
        fix.undo = true
        fix:SetText("Undo")
        fix.tooltip = ("Stop taking %s off %s while the wheel's modifiers are held."):format(name, KG.KeyText(plain))
        fix.shared = sharedKey(plain)
        fix:Show()
    end
    frame.Footer:SetText(text)
    -- The text ends where the button starts (cut short if it must be; its tooltip explains).
    frame.Footer:SetPoint("RIGHT", fix:IsShown() and fix or frame, fix:IsShown() and "LEFT" or "RIGHT", -6, 0)
end

local function refreshRows(list)
    for i, row in ipairs(rows) do
        local slice = list[i]
        row:SetShown(slice ~= nil)
        if slice then
            row.line = slice.emote == nil
            local label = ns.Slices.Label(slice)
            if row.line then label = GREY:format(SLASH[slice.chat] or "?") .. " " .. label end
            if row.line and form:IsShown() and editIndex == i then label = "> " .. label end
            row.Text:SetText(label)
            row:GetHighlightTexture():SetAlpha(row.line and 1 or 0)
            row.Up:SetEnabled(i > 1)
            row.Up:SetAlpha(i > 1 and 1 or 0.3)
            row.Down:SetEnabled(i < #list)
            row.Down:SetAlpha(i < #list and 1 or 0.3)
        end
    end
    frame.Empty:SetShown(#list == 0)
end

local function refreshEmotes()
    local query, shown = searchBox:GetText(), {}
    for _, e in ipairs(ns.Emotes.All()) do
        local score = query:match("%S") and ns.FuzzyScore(query, e.label)
        if not query:match("%S") or score then shown[#shown + 1] = { e = e, score = score or 0 } end
    end
    if query:match("%S") then
        table.sort(shown, function(a, b)
            if a.score ~= b.score then return a.score > b.score end
            return a.e.label < b.e.label
        end)
    end
    local data = {}
    for i, s in ipairs(shown) do data[i] = s.e end
    scrollBox:SetDataProvider(CreateDataProvider(data), ScrollBoxConstants.RetainScrollPosition)
end

function Editor:Refresh()
    if not (frame and frame:IsShown()) then return end
    local wheels = ns.Data.Wheels()
    if not wheels[selected] then
        selected = nil
        for slot = 1, ns.MAX_WHEELS do
            if wheels[slot] then selected = slot; break end
        end
    end
    -- The form belongs to one wheel, and to a line still on it.
    if form:IsShown() then
        local slice = editIndex and slices()[editIndex]
        if editSlot ~= selected or (editIndex and not (slice and slice.emote == nil)) then
            hideForm()
        end
    end
    frame.Own:SetChecked(ns.Data.IsCharacterSpecific())
    refreshTabs(wheels)

    local w = wheel()
    local has = w ~= nil
    local editing = has and form:IsShown()
    for _, f in ipairs({ frame.Name, frame.Rename, frame.Delete, frame.ListHeader, frame.Left, frame.Footer }) do
        f:SetShown(has)
    end
    frame.List:SetShown(has and not editing)
    searchBox:SetShown(has and not editing)
    frame.AddLine:SetShown(has and not editing)
    frame.NoWheels:SetShown(not has)
    if not w then
        frame.KeyFix:Hide()
        return
    end

    local list = w.slices
    frame.Name:SetText(w.name)
    frame.ListHeader:SetText(("On the wheel (%d/%d)"):format(#list, ns.MAX_EMOTES))
    refreshRows(list)
    if editing then updateSave() else refreshEmotes() end
    refreshFooter(w)
end

function Editor:Toggle()
    if not frame then create() end
    frame:SetShown(not frame:IsShown())
end
