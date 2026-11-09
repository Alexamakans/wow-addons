-- A trainer window you can open anywhere (/trainer show): every spell your
-- class trainer teaches, with icon, rank, required level, cost, and the same
-- Available / Unavailable / Known filters a trainer has. Rows come from
-- Plan.Rows; this file only draws them.
local _, ns = ...
local Window = {}
ns.Window = Window

local WIDTH, HEIGHT = 380, 520
local ROW_HEIGHT, ICON_SIZE = 44, 36
local NAME_WIDTH = 200
local FILTERS = {
    { key = "showAvailable", label = "|cff40c040Available|r" },
    { key = "showUnavailable", label = "|cffff4040Unavailable|r" },
    { key = "showKnown", label = "|cff808080Known|r" },
}
local NAME_COLOR = {
    available = { 1, 0.82, 0 },
    unavailable = { 0.6, 0.6, 0.6 },
    used = { 0.5, 0.5, 0.5 },
}

local frame, scrollBox, checks
local selected = {} -- ns.Key(service) -> true; kept while the window is closed, for the session

local money = function(copper) return ns.Money(copper) end

local function showTooltip(row)
    ns.ShowServiceTooltip(row, row.data.service)
end

local function buildRow(row)
    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetSize(ICON_SIZE, ICON_SIZE)
    row.Icon:SetPoint("LEFT", 4, 0)

    row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.Name:SetPoint("TOPLEFT", row.Icon, "TOPRIGHT", 8, -3)
    row.Name:SetWidth(NAME_WIDTH)
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)

    row.Sub = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Sub:SetPoint("BOTTOMLEFT", row.Icon, "BOTTOMRIGHT", 8, 3)
    row.Sub:SetWidth(NAME_WIDTH)
    row.Sub:SetJustifyH("LEFT")

    row.Cost = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Cost:SetPoint("RIGHT", -6, 0)
    row.Cost:SetJustifyH("RIGHT")

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)

    row.Selected = row:CreateTexture(nil, "BACKGROUND")
    row.Selected:SetAllPoints()
    row.Selected:SetColorTexture(0.25, 0.55, 1, 0.3)

    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self)
        local key = ns.Key(self.data.service)
        selected[key] = not selected[key] or nil
        self.Selected:SetShown(selected[key] == true)
        Window:UpdateFooter()
    end)
end

local function initRow(row, data)
    if not row.Icon then buildRow(row) end
    row.data = data
    local s, status = data.service, data.status
    row.Selected:SetShown(selected[ns.Key(s)] == true)

    row.Icon:SetTexture(s.icon or (s.spellID and C_Spell.GetSpellTexture(s.spellID)) or QUESTION_MARK_ICON)
    row.Icon:SetDesaturated(status ~= "available")
    row.Icon:SetAlpha(status == "used" and 0.6 or 1)

    row.Name:SetText(s.name .. (s.rank and (" |cff808080(" .. s.rank .. ")|r") or ""))
    row.Name:SetTextColor(unpack(NAME_COLOR[status]))

    if status == "used" then
        row.Sub:SetText("|cff808080Known|r")
        row.Cost:SetText("")
    else
        local req = s.level > 1 and ("Requires Level " .. s.level) or ""
        row.Sub:SetText(status == "unavailable" and ("|cffff4040" .. req .. "|r") or req)
        row.Cost:SetText(money(s.cost))
    end
end

local function create()
    frame = CreateFrame("Frame", "TrainerPlanFrame", UIParent, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_HideButtonBar(frame)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetScript("OnShow", function() Window:Refresh() end)
    frame:Hide()
    table.insert(UISpecialFrames, "TrainerPlanFrame") -- Esc closes it

    -- Filters, like the trainer's filter menu.
    checks = {}
    local x = 10
    for _, f in ipairs(FILTERS) do
        local check = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
        check:SetSize(24, 24)
        check:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -26)
        check.Text:SetText(f.label)
        check:SetScript("OnClick", function(self)
            ns.settings[f.key] = self:GetChecked()
            Window:Refresh()
        end)
        checks[f.key] = check
        x = x + 24 + check.Text:GetStringWidth() + 16
    end

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -54)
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
    frame.Empty:SetWidth(WIDTH - 60)

    frame.Footer = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.Footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 9)
    frame.Footer:SetJustifyH("LEFT")

    -- Selected spells: count and total cost, with a button to clear them.
    frame.Clear = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.Clear:SetSize(56, 20)
    frame.Clear:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -8, 5)
    frame.Clear:SetText("Clear")
    frame.Clear:SetScript("OnClick", function()
        wipe(selected)
        Window:Refresh()
    end)

    frame.SelectedText = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.SelectedText:SetPoint("RIGHT", frame.Clear, "LEFT", -6, 0)
    frame.SelectedText:SetJustifyH("RIGHT")
end

function Window:UpdateFooter()
    local level = UnitLevel("player")
    local services = ns.Plan.Services()
    local now = services and ns.Plan.TrainNow(services, level) or {}
    local cost = 0
    for _, s in ipairs(now) do cost = cost + s.cost end
    frame.Footer:SetText(#now > 0 and ("Train now: %d — %s"):format(#now, money(cost)) or "Nothing to train now.")

    local count, selectedCost = ns.Plan.SelectedTotal(selected)
    frame.SelectedText:SetText(count > 0 and ("|cff7fbfffSelected: %d — %s|r"):format(count, money(selectedCost))
        or "|cff808080Click spells to sum costs|r")
    frame.Clear:SetEnabled(count > 0)
end

function Window:Refresh()
    if not (frame and frame:IsShown()) then return end
    local level = UnitLevel("player")
    frame:SetTitle(("%s Trainer"):format(UnitClass("player")))
    for key, check in pairs(checks) do check:SetChecked(ns.settings[key]) end

    local rows = ns.Plan.Rows(level, ns.settings)
    scrollBox:SetDataProvider(CreateDataProvider(rows or {}), ScrollBoxConstants.RetainScrollPosition)
    if not rows then
        frame.Empty:SetText(("No trainer data for %s yet.\nVisit your class trainer once."):format(UnitClass("player")))
    elseif #rows == 0 then
        frame.Empty:SetText("Nothing matches the filters.")
    end
    frame.Empty:SetShown(not rows or #rows == 0)
    self:UpdateFooter()
end

function Window:Toggle()
    if not frame then create() end
    frame:SetShown(not frame:IsShown())
end

-- Known spells and level change what the window shows.
for _, event in ipairs({ "SPELLS_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "PLAYER_LEVEL_UP" }) do
    -- UnitLevel catches up just after PLAYER_LEVEL_UP.
    ns.On(event, function() C_Timer.After(0.5, function() Window:Refresh() end) end)
end
