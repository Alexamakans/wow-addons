-- "Train now" panel: a small on-screen list of the spells you can train right
-- now, each with its cost, and the total. Hidden when there's nothing to
-- train. Hover a spell for its tooltip. Move it in Edit Mode (Esc > Edit Mode): it shows the Edit Mode
-- highlight there and can be dragged; the position is saved. It's pinned at
-- the point chosen in the options (top right by default): that point stays
-- put while the list grows and shrinks.
--
-- Blizzard's Edit Mode selection template calls EditModeManagerFrame
-- methods meant for Blizzard's own systems, so this panel draws the same
-- highlight itself and listens to the EditMode.Enter/Exit events.
local _, ns = ...
local Panel = {}
ns.Panel = Panel

local WIDTH = 270
local PAD, LINE, ICON = 8, 18, 16
local COST_WIDTH = 90
local NAME_WIDTH = WIDTH - 2 * PAD - ICON - 4 - COST_WIDTH - 6

-- Same nine-slice layout and atlases Edit Mode uses for its own frames.
local HIGHLIGHT_LAYOUT = {
    ["TopRightCorner"] = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = 8, y = 8 },
    ["TopLeftCorner"] = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = -8, y = 8 },
    ["BottomLeftCorner"] = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = -8, y = -8 },
    ["BottomRightCorner"] = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = 8, y = -8 },
    ["TopEdge"] = { atlas = "_%s-NineSlice-EdgeTop" },
    ["BottomEdge"] = { atlas = "_%s-NineSlice-EdgeBottom" },
    ["LeftEdge"] = { atlas = "!%s-NineSlice-EdgeLeft" },
    ["RightEdge"] = { atlas = "!%s-NineSlice-EdgeRight" },
    ["Center"] = { atlas = "%s-NineSlice-Center", x = -8, y = 8, x1 = 8, y1 = -8 },
}
local HIGHLIGHT_KIT = "editmode-actionbar-highlight"

-- Pin points for the options dropdown: { point, label }.
Panel.ANCHORS = {
    { "TOPLEFT", "Top left" }, { "TOP", "Top middle" }, { "TOPRIGHT", "Top right" },
    { "LEFT", "Middle left" }, { "CENTER", "Middle" }, { "RIGHT", "Middle right" },
    { "BOTTOMLEFT", "Bottom left" }, { "BOTTOM", "Bottom middle" }, { "BOTTOMRIGHT", "Bottom right" },
}

local frame
local rows = {}
local editing = false

local money = function(copper) return ns.CostText(copper) end

local function getRow(i)
    local row = rows[i]
    if row then return row end
    row = {}
    row.icon = frame:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON, ICON)
    row.name = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.name:SetWidth(NAME_WIDTH)
    row.cost = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.cost:SetJustifyH("RIGHT")
    row.cost:SetWidth(COST_WIDTH)
    -- Hover area for the tooltip: reacts to the mouse moving over it but lets
    -- clicks through, so the panel stays click-through (and draggable in Edit Mode).
    row.hover = CreateFrame("Frame", nil, frame)
    row.hover:SetHeight(LINE)
    row.hover:SetMouseMotionEnabled(true)
    row.hover:SetMouseClickEnabled(false)
    row.hover:SetScript("OnEnter", function(self) ns.ShowServiceTooltip(self, self.service) end)
    row.hover:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = row
    return row
end

local function placeRow(row, y)
    row.icon:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, y)
    row.cost:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD, y - 2)
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 4, -2)
    row.hover:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, y + 1)
    row.hover:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, y + 1)
end

local function showRow(row, shown)
    row.icon:SetShown(shown); row.name:SetShown(shown); row.cost:SetShown(shown); row.hover:SetShown(shown)
end

local function applyPosition()
    local s = ns.settings
    frame:ClearAllPoints()
    frame:SetPoint(s.panelPoint, UIParent, s.panelRelPoint, s.panelX, s.panelY)
end

-- How far along a point is across (0 = left, 1 = right) and up (0 = bottom, 1 = top).
local function fractions(point)
    local h = point:find("LEFT") and 0 or point:find("RIGHT") and 1 or 0.5
    local v = point:find("BOTTOM") and 0 or point:find("TOP") and 1 or 0.5
    return h, v
end

-- Re-anchors the panel at the chosen pin point, relative to the same point of
-- the screen, without moving it, and saves that. Dragging leaves the panel
-- anchored wherever the game likes, so this runs after every drag too.
local function pin()
    local left, bottom, width, height = frame:GetRect()
    if not left then return end
    local s = ns.settings
    local h, v = fractions(s.panelAnchor)
    local x = left + width * h - UIParent:GetWidth() * h
    local y = bottom + height * v - UIParent:GetHeight() * v
    s.panelPoint, s.panelRelPoint = s.panelAnchor, s.panelAnchor
    s.panelX, s.panelY = math.floor(x + 0.5), math.floor(y + 0.5)
    applyPosition()
end

local function create()
    frame = CreateFrame("Frame", "TrainerPlanPanel", UIParent)
    frame:SetWidth(WIDTH)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetDontSavePosition(true) -- the position lives in TrainerPlanSettings
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) if editing then self:StartMoving() end end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        pin()
    end)
    frame:EnableMouse(false) -- click-through, except in Edit Mode

    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.45)

    -- Two sections: what you can train now, and what comes next.
    frame.sections = {}
    for _, key in ipairs({ "now", "next" }) do
        local section = {}
        section.title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        section.totalLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        section.total = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        section.total:SetJustifyH("RIGHT")
        frame.sections[key] = section
    end

    -- Both sections combined, shown when both are.
    frame.TotalLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    frame.TotalLabel:SetText("Total")
    frame.Total = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.Total:SetJustifyH("RIGHT")

    frame.Empty = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")

    -- Edit Mode highlight and label, shown only while editing.
    frame.Highlight = CreateFrame("Frame", nil, frame, "NineSliceCodeTemplate")
    frame.Highlight:SetAllPoints()
    if C_Texture.GetAtlasInfo(HIGHLIGHT_KIT .. "-NineSlice-Corner") then
        NineSliceUtil.ApplyLayout(frame.Highlight, HIGHLIGHT_LAYOUT, HIGHLIGHT_KIT)
    else
        local t = frame.Highlight:CreateTexture(nil, "OVERLAY")
        t:SetAllPoints()
        t:SetColorTexture(0.25, 0.55, 1, 0.3)
    end
    frame.Highlight:Hide()

    applyPosition()
end

local function hideSection(section)
    section.title:Hide(); section.totalLabel:Hide(); section.total:Hide()
end

-- Copper, red when you can't afford it.
local function affordable(copper)
    return GetMoney() >= copper and money(copper) or ("|cffff4040" .. money(copper) .. "|r")
end

-- Draws a titled list of spells with its total (labelled `totalLabel`),
-- starting at y and row index `first`. Upcoming spells are dimmed. Returns the
-- next y, the next row index and the total.
local function drawSection(section, title, list, y, first, upcoming, totalLabel)
    section.title:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, y)
    section.title:SetText(title)
    section.title:Show()
    y = y - LINE - 2

    local total = 0
    for i, s in ipairs(list) do
        local row = getRow(first + i - 1)
        placeRow(row, y)
        row.icon:SetTexture(s.icon or (s.spellID and C_Spell.GetSpellTexture(s.spellID)) or QUESTION_MARK_ICON)
        row.icon:SetDesaturated(upcoming)
        row.name:SetText(ns.Plan.Label(s))
        row.name:SetTextColor(upcoming and 0.7 or 1, upcoming and 0.7 or 1, upcoming and 0.7 or 1)
        row.cost:SetText(money(s.cost))
        row.hover.service = s
        showRow(row, true)
        total = total + s.cost
        y = y - LINE
    end

    y = y - 4
    section.totalLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, y)
    section.total:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD, y)
    section.totalLabel:SetText(totalLabel)
    section.total:SetText(affordable(total))
    section.totalLabel:Show(); section.total:Show()
    return y - LINE, first + #list, total
end

function Panel:Refresh()
    if not ns.settings then return end
    if not frame then create() end
    local level = UnitLevel("player")
    local services = ns.Plan.Services()
    local now = services and ns.Plan.TrainNow(services, level) or {}
    local nextLevel, upcoming
    if services and ns.settings.panelShowNext then
        nextLevel, upcoming = ns.Plan.NextLevel(services, level)
    end

    if not ns.settings.showPanel or (#now == 0 and not upcoming and not editing) then
        frame:Hide()
        return
    end

    local y, row = -PAD, 1
    local sections = frame.sections
    local both = #now > 0 and upcoming ~= nil
    local label = both and "Subtotal" or "Total"
    local nowTotal, nextTotal = 0, 0
    frame.Empty:Hide()
    if #now > 0 then
        y, row, nowTotal = drawSection(sections.now, "Train now", now, y, row, false, label)
    elseif not upcoming then
        -- Only reached in Edit Mode: something to see and drag.
        hideSection(sections.now)
        frame.Empty:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, y)
        frame.Empty:SetText("Nothing to train right now")
        frame.Empty:Show()
        y = y - LINE
    else
        hideSection(sections.now)
    end

    if upcoming then
        if row > 1 then y = y - 6 end -- gap after "Train now"
        y, row, nextTotal = drawSection(sections.next, ("Next at level %d"):format(nextLevel), upcoming, y, row, true, label)
    else
        hideSection(sections.next)
    end

    if both then
        y = y - 4
        frame.TotalLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, y)
        frame.Total:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD, y)
        frame.Total:SetText(affordable(nowTotal + nextTotal))
        frame.TotalLabel:Show(); frame.Total:Show()
        y = y - LINE
    else
        frame.TotalLabel:Hide(); frame.Total:Hide()
    end

    for i = row, #rows do
        showRow(rows[i], false)
    end

    frame:SetHeight(-y + PAD - 4)
    frame:Show()
    local s = ns.settings
    if s.panelPoint ~= s.panelAnchor or s.panelRelPoint ~= s.panelAnchor then pin() end
end

function Panel:SetEditing(on)
    editing = on
    if not frame then create() end
    frame:EnableMouse(on)
    frame.Highlight:SetShown(on)
    self:Refresh()
end

function Panel:ResetPosition()
    local s, d = ns.settings, ns.DEFAULTS
    s.panelPoint, s.panelRelPoint, s.panelX, s.panelY = d.panelPoint, d.panelRelPoint, d.panelX, d.panelY
    if frame then
        applyPosition()
        self:Refresh() -- re-pins at the chosen point
    end
end

ns.On("PLAYER_LOGIN", function()
    EventRegistry:RegisterCallback("EditMode.Enter", function() Panel:SetEditing(true) end, Panel)
    EventRegistry:RegisterCallback("EditMode.Exit", function() Panel:SetEditing(false) end, Panel)
    Panel:Refresh()
end)

ns.On("PLAYER_MONEY", function() Panel:Refresh() end)
for _, event in ipairs({ "SPELLS_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "PLAYER_LEVEL_UP" }) do
    -- UnitLevel catches up just after PLAYER_LEVEL_UP.
    ns.On(event, function() C_Timer.After(0.5, function() Panel:Refresh() end) end)
end
