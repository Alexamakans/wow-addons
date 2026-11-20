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
-- Two lines per row. Top: name, then level/race/class in grey. Bottom: the reason.
-- On the right, last seen (top) and the date added (bottom), then the row's controls.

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
    row.Seen = text(row, "GameFontHighlightSmall")
    row.Seen:SetJustifyH("RIGHT")
    row.Added = text(row, "GameFontDisableSmall")
    row.Added:SetJustifyH("RIGHT")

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
    row.Remove:SetPoint("RIGHT", 0, 0)
    row.Remove:SetScript("OnClick", function() ns.Store:Untag(row.data.entry.name) end)
    row.Remove:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Remove from my list")
        GameTooltip:Show()
    end)
    row.Remove:SetScript("OnLeave", GameTooltip_Hide)

    row.Forget = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.Forget:SetSize(64, 22)
    row.Forget:SetPoint("RIGHT", -2, 0)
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

-- Places the texts for a row whose controls take `controls` pixels on the right.
local function layout(row, indent, controls)
    local right = -(controls + 8)
    row.Name:ClearAllPoints()
    row.Name:SetPoint("TOPLEFT", 8 + indent, -5)
    row.Seen:ClearAllPoints()
    row.Seen:SetPoint("TOPRIGHT", right, -6)
    row.Added:ClearAllPoints()
    row.Added:SetPoint("BOTTOMRIGHT", right, 6)
    row.Reason:ClearAllPoints()
    row.Reason:SetPoint("BOTTOMLEFT", 8 + indent, 6)
    row.Reason:SetPoint("RIGHT", row.Added, "LEFT", -12, 0)
    row.Info:SetPoint("RIGHT", row.Seen, "LEFT", -12, 0)
end

local function entryTexts(row, entry)
    local level, class, race = ns.Store:Info(entry.name)
    row.Name:SetText(ns.ClassColored(entry.name, class))
    row.Info:SetText(ns.InfoText(level, class, race))
    local reason = (entry.reason and entry.reason ~= "") and entry.reason or "|cff808080no reason given|r"
    row.Reason:SetText(reason)
    row.Seen:SetText(lastSeen(entry.name))
    row.Added:SetText(entry.added and ("added " .. date("%Y-%m-%d", entry.added)) or "")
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
        layout(row, 0, 24)
    elseif data.kind == "entry" then
        entryTexts(row, data.entry)
        row.Check:SetPoint("RIGHT", -2, 0)
        row.Check:SetChecked(not ns.Store:IsEntryOff(data.owner, data.key))
        layout(row, INDENT, 26)
    else
        row.Name:SetText((expanded[data.owner] and "- " or "+ ") .. data.label)
        row.Info:SetText(data.via)
        row.Reason:SetText(("%d tagged"):format(data.count))
        row.Seen:SetText(data.heard)
        row.Added:SetText("")
        row.Check:SetPoint("RIGHT", row.Forget, "LEFT", -6, 0)
        row.Check:SetChecked(not ns.Store:IsSourceOff(data.owner))
        layout(row, 0, 64 + 6 + 24)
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
    view:SetElementExtent(ROW_HEIGHT)
    view:SetElementInitializer("Button", initRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

    frame.Empty = frame.Inset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.Empty:SetPoint("CENTER")
    frame.Empty:SetWidth(WIDTH - 80)

    -- Short messages from the add bar ("Use a full name"), under the boxes.
    frame.Status = frame:CreateFontString(nil, "ARTWORK", "GameFontRedSmall")
    frame.Status:SetPoint("TOPLEFT", nameBox, "BOTTOMLEFT", -4, -2)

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
