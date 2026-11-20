-- The list window (/kos): your own tags, and the lists other players share with you.
-- Rows come from ns.Store; this file only draws them and passes clicks back.
local _, ns = ...
local Window = {}
ns.Window = Window

local WIDTH, VISIBLE_ROWS = 760, 14
local ROW_HEIGHT = 22
local HEIGHT = 86 + VISIBLE_ROWS * ROW_HEIGHT + 28
local INDENT = 14

local frame, scrollBox, nameBox, reasonBox, addButton, ownTab, sourcesTab
local tab = "own"
local expanded = {} -- owner -> true, for the session
local status = ""

local function redraw() Window:Refresh() end

local function lastSeen(name)
    local s = ns.Store:Sighting(name)
    return s and s.time and ns.Ago(GetServerTime() - s.time) or "never seen"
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

-- Column left edges and widths; the controls sit at the right.
local COLUMNS = {
    Name = { 6, 130 }, Info = { 140, 140 }, Reason = { 284, 150 }, Added = { 438, 64 }, Seen = { 506, 100 },
}

local function buildRow(row)
    for key, col in pairs(COLUMNS) do
        local fs = row:CreateFontString(nil, "ARTWORK", key == "Name" and "GameFontNormal" or "GameFontHighlightSmall")
        fs:SetPoint("LEFT", col[1], 0)
        fs:SetWidth(col[2])
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        row[key] = fs
    end

    row.Check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.Check:SetSize(24, 24)
    row.Check:SetPoint("LEFT", 610, 0)
    row.Check:SetScript("OnClick", function(self)
        local d = row.data
        if d.kind == "source" then
            ns.Store:SetSourceOff(d.owner, not self:GetChecked())
        else
            ns.Store:SetEntryOff(d.owner, d.key, not self:GetChecked())
        end
    end)

    row.Remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.Remove:SetSize(22, ROW_HEIGHT - 2)
    row.Remove:SetPoint("RIGHT", -2, 0)
    row.Remove:SetText("X")
    row.Remove:SetScript("OnClick", function() ns.Store:Untag(row.data.entry.name) end)

    row.Forget = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.Forget:SetSize(60, ROW_HEIGHT - 2)
    row.Forget:SetPoint("RIGHT", -2, 0)
    row.Forget:SetText("Forget")
    row.Forget:SetScript("OnClick", function()
        local d = row.data
        StaticPopup_Show("KILLONSIGHT_FORGET", d.label, nil, d.owner)
    end)

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)

    row:SetScript("OnClick", function()
        local d = row.data
        if d.kind == "source" then
            expanded[d.owner] = not expanded[d.owner] or nil
            Window:Refresh()
        end
    end)
end

local function entryColumns(row, entry, indent)
    local level, class, race = ns.Store:Info(entry.name)
    row.Name:ClearAllPoints()
    row.Name:SetPoint("LEFT", COLUMNS.Name[1] + indent, 0)
    row.Name:SetWidth(COLUMNS.Name[2] - indent)
    row.Name:SetText(ns.ClassColored(entry.name, class))
    row.Info:SetText(ns.InfoText(level, class, race))
    row.Reason:SetText((entry.reason and entry.reason ~= "") and entry.reason or "|cff999999no reason|r")
    row.Added:SetText(entry.added and date("%Y-%m-%d", entry.added) or "")
    row.Seen:SetText(lastSeen(entry.name))
end

local function initRow(row, data)
    if not row.Name then buildRow(row) end
    row.data = data
    row.Remove:SetShown(data.kind == "own")
    row.Forget:SetShown(data.kind == "source")
    row.Check:SetShown(data.kind ~= "own")
    if data.kind == "own" then
        entryColumns(row, data.entry, 0)
    elseif data.kind == "entry" then
        entryColumns(row, data.entry, INDENT)
        row.Check:SetChecked(not ns.Store:IsEntryOff(data.owner, data.key))
    else
        row.Name:ClearAllPoints()
        row.Name:SetPoint("LEFT", COLUMNS.Name[1], 0)
        row.Name:SetWidth(COLUMNS.Name[2])
        row.Name:SetText((expanded[data.owner] and "- " or "+ ") .. data.label)
        row.Info:SetText(data.via)
        row.Reason:SetText(("%d entr%s"):format(data.count, data.count == 1 and "y" or "ies"))
        row.Added:SetText("")
        row.Seen:SetText(data.heard)
        row.Check:SetChecked(not ns.Store:IsSourceOff(data.owner))
    end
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

local function setTab(which)
    tab = which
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

    ownTab = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    ownTab:SetSize(110, 22)
    ownTab:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -30)
    ownTab:SetText("My list")
    ownTab:SetScript("OnClick", function() setTab("own") end)
    sourcesTab = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    sourcesTab:SetSize(110, 22)
    sourcesTab:SetPoint("LEFT", ownTab, "RIGHT", 4, 0)
    sourcesTab:SetText("Sources")
    sourcesTab:SetScript("OnClick", function() setTab("sources") end)

    nameBox = editBox(150, 48)
    nameBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 22, -58)
    reasonBox = editBox(380, ns.Codec.REASON_MAX)
    reasonBox:SetPoint("LEFT", nameBox, "RIGHT", 12, 0)
    addButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    addButton:SetSize(70, 22)
    addButton:SetPoint("LEFT", reasonBox, "RIGHT", 8, 0)
    addButton:SetText("Add")
    addButton:SetScript("OnClick", add)
    frame.NameLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    frame.NameLabel:SetPoint("BOTTOMLEFT", nameBox, "TOPLEFT", -4, 0)
    frame.NameLabel:SetText("First Last")
    frame.ReasonLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    frame.ReasonLabel:SetPoint("BOTTOMLEFT", reasonBox, "TOPLEFT", -4, 0)
    frame.ReasonLabel:SetText("Reason (optional)")

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -86)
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
    frame.Empty:SetWidth(WIDTH - 80)

    frame.Footer = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.Footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 9)
    frame.Footer:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
    frame.Footer:SetJustifyH("LEFT")
    frame.Footer:SetWordWrap(false)

    -- Scripts last: everything they use exists now.
    frame:SetScript("OnShow", redraw)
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
    ownTab:SetEnabled(not isOwn)
    sourcesTab:SetEnabled(isOwn)
    for _, w in ipairs({ nameBox, reasonBox, addButton, frame.NameLabel, frame.ReasonLabel }) do w:SetShown(isOwn) end
    local rows = isOwn and ownRows() or sourceRows()
    scrollBox:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
    if #rows == 0 then
        frame.Empty:SetText(isOwn and "Nobody tagged yet. Add a name above, or right-click a player."
            or "Nobody has shared a list with you yet. Friends and guildmates with KillOnSight will appear here.")
    end
    frame.Empty:SetShown(#rows == 0)
    frame.Footer:SetText(status)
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
