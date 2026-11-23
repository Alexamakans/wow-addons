-- The emote picker: the wheel's emotes on the left (in wheel order, top then
-- clockwise), every emote on the right. Click an emote on the right to add it.
local _, ns = ...
local Editor = {}
ns.Editor = Editor

local WIDTH, HEIGHT = 520, 470
local ROW_HEIGHT = 22
local TAGS = "|cff808080%s|r"

local frame, searchBox, scrollBox, rows

-- Stopgap until the editor works on whole wheels: wheel 1's emotes as a token list.
local function chosen()
    local wheel = ns.Data.Get(1)
    local list = {}
    for i, slice in ipairs(wheel and wheel.slices or {}) do list[i] = slice.emote end
    return list
end

local function save(list)
    local wheel = ns.Data.Get(1)
    if not wheel then return end
    wheel.slices = {}
    for i, t in ipairs(list) do wheel.slices[i] = { emote = t } end
end

local function isChosen(token)
    for _, t in ipairs(chosen()) do
        if t == token then return true end
    end
    return false
end

local function tags(e)
    local t = {}
    if e.animated then t[#t + 1] = "animation" end
    if e.speech then t[#t + 1] = "voice" end
    return #t > 0 and TAGS:format(table.concat(t, ", ")) or ""
end

local function iconButton(parent, texture, tooltip, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(18, 18)
    b:SetNormalTexture(texture)
    b:SetHighlightTexture(texture, "ADD")
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(tooltip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    return b
end

local function move(i, by)
    local list = chosen()
    local j = i + by
    if j < 1 or j > #list then return end
    list[i], list[j] = list[j], list[i]
    save(list)
    Editor:Refresh()
end

local function remove(i)
    local list = chosen()
    table.remove(list, i)
    save(list)
    Editor:Refresh()
end

local function add(token)
    local list = chosen()
    if #list >= ns.MAX_EMOTES or isChosen(token) then return end
    list[#list + 1] = token
    save(list)
    Editor:Refresh()
end

-- One of the 16 rows on the left.
local function createRow(parent, i)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(200, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 6, -6 - (i - 1) * ROW_HEIGHT)
    row.Index = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    row.Index:SetPoint("LEFT", 2, 0)
    row.Index:SetWidth(18)
    row.Index:SetJustifyH("RIGHT")
    row.Index:SetText(i)
    row.Text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.Text:SetPoint("LEFT", row.Index, "RIGHT", 6, 0)
    row.Remove = iconButton(row, "Interface\\Buttons\\UI-GroupLoot-Pass-Up", "Remove", function() remove(i) end)
    row.Remove:SetPoint("RIGHT", -2, 0)
    row.Down = iconButton(row, "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up", "Move later", function() move(i, 1) end)
    row.Down:SetPoint("RIGHT", row.Remove, "LEFT", -2, 0)
    row.Up = iconButton(row, "Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-Up", "Move earlier", function() move(i, -1) end)
    row.Up:SetPoint("RIGHT", row.Down, "LEFT", -2, 0)
    return row
end

local function initAllRow(button, e)
    if not button.Text then
        button.Text = button:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        button.Text:SetPoint("LEFT", 6, 0)
        button.Tags = button:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        button.Tags:SetPoint("RIGHT", -6, 0)
        button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    end
    local on = isChosen(e.token)
    button.Text:SetText(on and ("|cff808080%s|r"):format(e.label) or e.label)
    button.Tags:SetText(tags(e))
    button:SetScript("OnClick", function() add(e.token) end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("/" .. e.label:lower())
        if on then
            GameTooltip:AddLine("Already on the wheel.", 0.6, 0.6, 0.6)
        elseif #chosen() >= ns.MAX_EMOTES then
            GameTooltip:AddLine(("The wheel is full (%d)."):format(ns.MAX_EMOTES), 1, 0.3, 0.3)
        else
            GameTooltip:AddLine("Click to add it to the wheel.", 0, 1, 0)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)
end

local function savePosition()
    local point, _, _, x, y = frame:GetPoint()
    ns.data.editorPoint = { point, x, y }
end

local function create()
    frame = CreateFrame("Frame", "EmoteWheelEditor", UIParent, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_HideButtonBar(frame)
    frame:SetTitle("EmoteWheel")
    frame:SetSize(WIDTH, HEIGHT)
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
    frame:SetScript("OnShow", function() Editor:Refresh() end)
    frame:Hide()
    table.insert(UISpecialFrames, "EmoteWheelEditor") -- Esc closes it

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -50)
    frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 28)

    -- Left: the wheel.
    frame.WheelHeader = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    frame.WheelHeader:SetPoint("TOPLEFT", 16, -32)
    local left = CreateFrame("Frame", nil, frame.Inset)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(214)
    rows = {}
    for i = 1, ns.MAX_EMOTES do rows[i] = createRow(left, i) end
    frame.Empty = left:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    frame.Empty:SetPoint("TOP", 0, -20)
    frame.Empty:SetWidth(190)
    frame.Empty:SetText("No emotes yet. Click one on the right to add it.")

    -- Right: every emote.
    searchBox = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
    searchBox:SetSize(WIDTH - 250, 20)
    searchBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 236, -27)
    searchBox:SetAutoFocus(false)
    searchBox:HookScript("OnTextChanged", function() Editor:Refresh() end)

    local divider = frame.Inset:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(1, 1, 1, 0.15)
    divider:SetWidth(1)
    divider:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, -4)
    divider:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", 0, 4)

    scrollBox = CreateFrame("Frame", nil, frame.Inset, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", left, "TOPRIGHT", 6, -4)
    scrollBox:SetPoint("BOTTOMRIGHT", -22, 4)
    local scrollBar = CreateFrame("EventFrame", nil, frame.Inset, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 6, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 6, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(ROW_HEIGHT)
    view:SetElementInitializer("Button", initAllRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

    frame.Footer = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.Footer:SetPoint("BOTTOMLEFT", 12, 9)
    frame.Footer:SetJustifyH("LEFT")
    frame.Footer:SetWordWrap(false)

    -- Guards the plain key's action while the wheel's modifiers are held, or stops (KeyGuard.lua).
    frame.KeyFix = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.KeyFix:SetSize(70, 20)
    frame.KeyFix:SetScript("OnClick", function(self)
        local ok
        if self.undo then ok = ns.KeyGuard.Undo() else ok = ns.KeyGuard.Fix() end
        if not ok then UIErrorsFrame:AddMessage("EmoteWheel: can't change key bindings in combat.", 1, 0.1, 0.1) end
        Editor:Refresh()
    end)
    frame.KeyFix:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.undo and "Undo" or "Fix")
        GameTooltip:AddLine(self.tooltip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame.KeyFix:SetScript("OnLeave", GameTooltip_Hide)

    local reset = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.Reset = reset
    reset:SetSize(80, 20)
    reset:SetPoint("BOTTOMRIGHT", -8, 4)
    frame.KeyFix:SetPoint("RIGHT", reset, "LEFT", -4, 0)
    reset:SetText("Defaults")
    reset:SetScript("OnClick", function()
        save(ns.DEFAULT_EMOTES)
        Editor:Refresh()
    end)
end

-- The key bound to the wheel, if any.
local function boundKey()
    local key = GetBindingKey and GetBindingKey("EMOTEWHEEL_OPEN")
    return key and (GetBindingText and GetBindingText(key) or key)
end

function Editor:Refresh()
    if not (frame and frame:IsShown()) then return end
    local list = chosen()
    frame.WheelHeader:SetText(("On the wheel (%d/%d)"):format(#list, ns.MAX_EMOTES))
    for i, row in ipairs(rows) do
        local token = list[i]
        row:SetShown(token ~= nil)
        if token then
            row.Text:SetText(ns.Emotes.Label(token))
            row.Up:SetEnabled(i > 1)
            row.Up:SetAlpha(i > 1 and 1 or 0.3)
            row.Down:SetEnabled(i < #list)
            row.Down:SetAlpha(i < #list and 1 or 0.3)
        end
    end
    frame.Empty:SetShown(#list == 0)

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

    local key = boundKey()
    local text = key and ("Hold |cffffd100%s|r for the wheel."):format(key)
        or "No key yet: bind |cffffd100Emote wheel|r in Options > Keybindings > EmoteWheel."
    local KG, fix = ns.KeyGuard, frame.KeyFix
    local base, _, label = KG.Conflict()
    local guarded = KG.Guarded()
    fix:Hide()
    if base then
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
        local plain = KG.BaseKey()
        local name = _G["BINDING_NAME_" .. guarded] or guarded
        text = ("%s: wheel. %s: %s."):format(key, KG.KeyText(plain), name)
        fix.undo = true
        fix:SetText("Undo")
        fix.tooltip = ("Stop taking %s off %s while the wheel's modifiers are held."):format(name, KG.KeyText(plain))
        fix:Show()
    end
    frame.Footer:SetText(text)
    -- The text ends where the buttons start (cut short if it must be; the button tooltip explains).
    frame.Footer:SetPoint("RIGHT", fix:IsShown() and fix or frame.Reset, "LEFT", -6, 0)
end

function Editor:Toggle()
    if not frame then create() end
    frame:SetShown(not frame:IsShown())
end
