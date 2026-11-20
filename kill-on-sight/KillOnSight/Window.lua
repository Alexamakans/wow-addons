-- The list window (/kos): your own tags, and the lists other players share with you.
-- Rows come from ns.Store; this file only draws them and passes clicks back.
local _, ns = ...
local Window = {}
ns.Window = Window

local WIDTH, VISIBLE_ROWS = 560, 9
local ROW_HEIGHT = 38
local TOP = 62 -- inset top below the title and the add bar
local HEIGHT = TOP + VISIBLE_ROWS * ROW_HEIGHT + 14
local INDENT = 16
local TABS = { { key = "own", label = "My list" }, { key = "sources", label = "Sources" } }

local frame, scrollBox, nameBox, reasonBox, addButton
local tab = "own"
local expanded = {} -- owner -> true, for the session
local status = ""

local function redraw() Window:Refresh() end
local listenForTab -- defined before create(); set up once, out of combat

local function lastSeen(name)
    local s = ns.Store:Sighting(name)
    return s and s.time and ("seen " .. ns.Ago(GetServerTime() - s.time)) or "never seen"
end

local function viaText(via)
    local parts = {}
    if via and via.bnet ~= nil then parts[#parts + 1] = "friend" end
    if via and via.guild then parts[#parts + 1] = "guild" end
    return table.concat(parts, ", ")
end

local function count(list)
    local n = 0
    for _ in pairs(list or {}) do n = n + 1 end
    return n
end

-- Rows -------------------------------------------------------------------------------
-- Top line: name, level/race/class in grey, and on the right when last seen and added.
-- Below it the reason, wrapped in full; rows grow to fit it. Controls sit at the right.

local function text(row, font)
    local fs = row:CreateFontString(nil, "ARTWORK", font)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function buildRow(row)
    row.Name = text(row, "GameFontNormal")
    row.Info = text(row, "GameFontDisableSmall")
    row.Info:SetPoint("LEFT", row.Name, "RIGHT", 8, 0)
    row.Reason = text(row, "GameFontHighlightSmall")
    row.Reason:SetWordWrap(true)
    row.Reason:SetJustifyV("TOP")
    row.Seen = text(row, "GameFontDisableSmall")
    row.Seen:SetJustifyH("RIGHT")

    row.Check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.Check:SetSize(24, 24)
    row.Check:SetScript("OnClick", function(self)
        local d = row.data
        if d.kind == "source" then
            ns.Store:SetSourceOff(d.owner, not self:GetChecked())
        else
            ns.Store:SetEntryOff(d.owner, d.key, not self:GetChecked())
        end
    end)
    row.Check:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(row.data.kind == "source" and "Use this player's list" or "Use this entry")
        GameTooltip:Show()
    end)
    row.Check:SetScript("OnLeave", GameTooltip_Hide)

    row.Remove = CreateFrame("Button", nil, row, "UIPanelCloseButton")
    row.Remove:SetSize(24, 24)
    row.Remove:SetPoint("TOPRIGHT", 0, -2)
    row.Remove:SetScript("OnClick", function() ns.Store:Untag(row.data.entry.name) end)
    row.Remove:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Remove from my list")
        GameTooltip:Show()
    end)
    row.Remove:SetScript("OnLeave", GameTooltip_Hide)

    row.Forget = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.Forget:SetSize(64, 22)
    row.Forget:SetPoint("TOPRIGHT", -2, -3)
    row.Forget:SetText("Forget")
    row.Forget:SetScript("OnClick", function()
        local d = row.data
        StaticPopup_Show("KILLONSIGHT_FORGET", d.label, nil, d.owner)
    end)

    local line = row:CreateTexture(nil, "BACKGROUND")
    line:SetPoint("BOTTOMLEFT", 4, 0)
    line:SetPoint("BOTTOMRIGHT", -4, 0)
    line:SetHeight(1)
    line:SetColorTexture(1, 1, 1, 0.06)

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.06)

    row:SetScript("OnClick", function()
        local d = row.data
        if d.kind == "source" then
            expanded[d.owner] = not expanded[d.owner] or nil
            Window:Refresh()
        end
    end)
end

-- Row geometry, shared by the layout and the height calculation.
local PAD, LINE = 6, 16

local function indentOf(data) return data.kind == "entry" and INDENT or 0 end

local function controlsOf(data)
    if data.kind == "own" then return 24 elseif data.kind == "entry" then return 26 end
    return 64 + 6 + 24
end

local function reasonWidth(data)
    local width = scrollBox:GetWidth()
    if width <= 0 then width = WIDTH - 46 end -- not laid out yet on the first show
    return width - 8 - indentOf(data) - controlsOf(data) - 8
end

local function reasonText(data)
    if data.kind == "source" then return ("%d tagged"):format(data.count) end
    local e = data.entry
    return (e.reason and e.reason ~= "") and e.reason or "|cff808080no reason given|r"
end

-- Hidden font strings in the reason's font: `meter` measures one line, `measure` a
-- wrapped block.
local meter, measure
local function fonts()
    if not meter then
        meter = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        meter:Hide()
        measure = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        measure:SetWordWrap(true)
        measure:Hide()
    end
end

local function wrappedReason(data)
    local width = reasonWidth(data)
    fonts()
    return ns.BreakLongWords(reasonText(data), width, meter), width
end

-- Height of a row: the top line plus the reason as wrapped at the row's width.
local function rowHeight(_, data)
    local text, width = wrappedReason(data)
    measure:SetWidth(width)
    measure:SetText(text)
    return PAD + LINE + math.max(measure:GetStringHeight(), 12) + PAD + 2
end

local function layout(row, data)
    local indent, right = indentOf(data), -(controlsOf(data) + 8)
    row.Name:ClearAllPoints()
    row.Name:SetPoint("TOPLEFT", 8 + indent, -PAD)
    row.Seen:ClearAllPoints()
    row.Seen:SetPoint("TOPRIGHT", right, -PAD - 1)
    row.Info:SetPoint("RIGHT", row.Seen, "LEFT", -12, 0)
    row.Reason:ClearAllPoints()
    row.Reason:SetPoint("TOPLEFT", 8 + indent, -PAD - LINE)
    local text, width = wrappedReason(data)
    row.Reason:SetWidth(width)
    row.Reason:SetText(text)
end

local function entryTexts(row, entry)
    local level, class, race = ns.Store:Info(entry.name)
    row.Name:SetText(ns.ClassColored(entry.name, class))
    row.Info:SetText(ns.InfoText(level, class, race))
    local seen = lastSeen(entry.name)
    row.Seen:SetText(entry.added and (seen .. "  ·  added " .. ns.Ago(GetServerTime() - entry.added)) or seen)
end

local function initRow(row, data)
    if not row.Name then buildRow(row) end
    row.data = data
    row.Remove:SetShown(data.kind == "own")
    row.Forget:SetShown(data.kind == "source")
    row.Check:SetShown(data.kind ~= "own")
    row.Check:ClearAllPoints()
    if data.kind == "own" then
        entryTexts(row, data.entry)
    elseif data.kind == "entry" then
        entryTexts(row, data.entry)
        row.Check:SetPoint("TOPRIGHT", -2, -2)
        row.Check:SetChecked(not ns.Store:IsEntryOff(data.owner, data.key))
    else
        row.Name:SetText((expanded[data.owner] and "- " or "+ ") .. data.label)
        row.Info:SetText(data.via)
        row.Seen:SetText(data.heard)
        row.Check:SetPoint("RIGHT", row.Forget, "LEFT", -6, 0)
        row.Check:SetChecked(not ns.Store:IsSourceOff(data.owner))
    end
    layout(row, data)
end

-- Add bar ----------------------------------------------------------------------------

local function add()
    local name = nameBox:GetText()
    if not ns.Store.Key(name) then
        status = "Use a full name: First Last."
        return Window:Refresh()
    end
    status = ""
    ns.Store:Tag(name, ns.Codec.CapReason(reasonBox:GetText()))
    nameBox:SetText("")
    reasonBox:SetText("")
    nameBox:ClearFocus()
    reasonBox:ClearFocus()
end

local function setTab(id)
    tab = TABS[id].key
    PanelTemplates_SetTab(frame, id)
    status = ""
    Window:Refresh()
end

-- Frame ------------------------------------------------------------------------------

local function savePosition()
    local point, _, _, x, y = frame:GetPoint()
    ns.settings.windowPoint, ns.settings.windowX, ns.settings.windowY = point, x, y
end

local function editBox(width, maxLetters)
    local box = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    box:SetSize(width, 20)
    box:SetAutoFocus(false)
    box:SetMaxLetters(maxLetters)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", add)
    return box
end

-- Tab with no box focused focuses the name box. The window hears every key while it's
-- open and passes all of them on to the game except that Tab. Changing whether keys
-- pass on is restricted in combat, so in combat nothing is held back (Tab targets as
-- usual), and keys are always passed on again on key up and when combat starts.
local function passKeys(on)
    if InCombatLockdown() then return end
    pcall(frame.SetPropagateKeyboardInput, frame, on)
end

local keysReady = false
listenForTab = function()
    if keysReady or InCombatLockdown() then return end
    pcall(frame.SetPropagateKeyboardInput, frame, true)
    if not frame:GetPropagateKeyboardInput() then return end -- never risk eating keys
    frame:SetScript("OnKeyDown", function(_, key)
        if key == "TAB" and tab == "own" and not InCombatLockdown() then
            passKeys(false)
            nameBox:SetFocus()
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

local function create()
    frame = CreateFrame("Frame", "KillOnSightFrame", UIParent, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_HideButtonBar(frame)
    frame:SetTitle("KillOnSight")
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
    frame:Hide()
    table.insert(UISpecialFrames, "KillOnSightFrame") -- Esc closes it

    nameBox = editBox(150, 48)
    reasonBox = editBox(170, ns.Codec.REASON_MAX)
    frame.NameLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    frame.NameLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -36)
    frame.NameLabel:SetText("Name")
    nameBox:SetPoint("LEFT", frame.NameLabel, "RIGHT", 10, 0)
    frame.ReasonLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    frame.ReasonLabel:SetPoint("LEFT", nameBox, "RIGHT", 12, 0)
    frame.ReasonLabel:SetText("Reason")
    reasonBox:SetPoint("LEFT", frame.ReasonLabel, "RIGHT", 10, 0)
    -- Tab moves between the two boxes (Shift+Tab goes back).
    nameBox:SetScript("OnTabPressed", function() reasonBox:SetFocus() end)
    reasonBox:SetScript("OnTabPressed", function() nameBox:SetFocus() end)
    addButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    addButton:SetSize(64, 22)
    addButton:SetPoint("LEFT", reasonBox, "RIGHT", 8, 0)
    addButton:SetText("Add")
    addButton:SetScript("OnClick", add)
    frame.SourcesHint = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.SourcesHint:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -36)
    frame.SourcesHint:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
    frame.SourcesHint:SetJustifyH("LEFT")
    frame.SourcesHint:SetText("Lists shared by friends and guildmates. Click a name to see their entries; untick to ignore.")

    for id, t in ipairs(TABS) do
        local tabButton = CreateFrame("Button", "KillOnSightFrameTab" .. id, frame, "PanelTabButtonTemplate")
        tabButton:SetID(id)
        tabButton:SetText(t.label)
        tabButton:SetScript("OnClick", function() setTab(id) end)
        if id == 1 then
            tabButton:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 12, 2)
        else
            tabButton:SetPoint("LEFT", _G["KillOnSightFrameTab" .. (id - 1)], "RIGHT", 4, 0)
        end
    end
    PanelTemplates_SetNumTabs(frame, #TABS)
    PanelTemplates_SetTab(frame, 1)

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -TOP)
    frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 6)

    scrollBox = CreateFrame("Frame", nil, frame.Inset, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", 4, -4)
    scrollBox:SetPoint("BOTTOMRIGHT", -22, 4)
    local scrollBar = CreateFrame("EventFrame", nil, frame.Inset, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 6, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 6, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtentCalculator(rowHeight)
    view:SetElementInitializer("Button", initRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

    frame.Empty = frame.Inset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.Empty:SetPoint("CENTER")
    frame.Empty:SetWidth(WIDTH - 80)

    -- Short messages from the add bar ("Use a full name"), under the boxes.
    frame.Status = frame:CreateFontString(nil, "ARTWORK", "GameFontRedSmall")
    frame.Status:SetPoint("TOPLEFT", nameBox, "BOTTOMLEFT", -4, -2)

    -- Scripts last: everything they use exists now.
    frame:SetScript("OnShow", function()
        listenForTab()
        redraw()
    end)
    listenForTab()
end

local function ownRows()
    local rows = {}
    for _, e in ipairs(ns.Store:Own()) do rows[#rows + 1] = { kind = "own", entry = e } end
    return rows
end

local function sourceRows()
    local rows, now = {}, GetServerTime()
    for _, s in ipairs(ns.Store:Sources()) do
        local label = s.label or "?"
        rows[#rows + 1] = { kind = "source", owner = s.owner, label = label, via = viaText(s.via),
            count = count(s.list), heard = s.lastSeen and ("heard " .. ns.Ago(now - s.lastSeen)) or "" }
        if expanded[s.owner] then
            local entries = {}
            for key, e in pairs(s.list or {}) do entries[#entries + 1] = { key = key, entry = e } end
            table.sort(entries, function(a, b) return a.key < b.key end)
            for _, x in ipairs(entries) do
                rows[#rows + 1] = { kind = "entry", owner = s.owner, key = x.key, entry = x.entry }
            end
        end
    end
    return rows
end

function Window:Refresh()
    if not (frame and frame:IsShown()) then return end
    local isOwn = tab == "own"
    for _, w in ipairs({ nameBox, reasonBox, addButton, frame.NameLabel, frame.ReasonLabel, frame.Status }) do
        w:SetShown(isOwn)
    end
    frame.SourcesHint:SetShown(not isOwn)
    local rows = isOwn and ownRows() or sourceRows()
    scrollBox:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
    if #rows == 0 then
        frame.Empty:SetText(isOwn and "Nobody tagged yet. Add a name above, or right-click a player."
            or "Nobody has shared a list with you yet. Friends and guildmates with KillOnSight will appear here.")
    end
    frame.Empty:SetShown(#rows == 0)
    frame.Status:SetText(status)
end

function Window:Toggle()
    if not frame then create() end
    frame:SetShown(not frame:IsShown())
end

ns.OnLoaded(function()
    StaticPopupDialogs["KILLONSIGHT_FORGET"] = {
        text = "Forget %s's list? It comes back if they share it again.",
        button1 = YES,
        button2 = NO,
        OnAccept = function(_, owner) ns.Store:Forget(owner) end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
    ns.Store:OnChange(redraw)
end)
