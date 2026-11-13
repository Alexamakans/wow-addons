-- QueueUI: an "Add to queue" row in the bottom-left of the profession window's schematic form:
-- a crafts box with -/+ arrows (Blizzard's CreateMultipleInputBox textures) and a button that
-- queues that many crafts of the open recipe for this character. Hidden for recraft, salvage,
-- linked/guild/NPC lists and the minimized window; shown with reagent prices off too.
local _, ns = ...

local QueueUI = {}
ns.QueueUI = QueueUI

local MAX_CRAFTS = 9999
local BOX_W, BOX_H, BUTTON_W = 40, 22, 100
local ARROW_W, ARROW_GAP = 23, 2
local EDGE_X, EDGE_Y = 28, 8 -- from the form's bottom-left, in line with the reagent slots
QueueUI.Height = BOX_H + 6 -- what Reagents lifts the totals table by

local row, box, minus, plus, button
local shownRecipe

local function value()
    return math.max(1, math.min(MAX_CRAFTS, math.floor(tonumber(box:GetText()) or 1)))
end

local function setValue(n)
    box:SetText(tostring(math.max(1, math.min(MAX_CRAFTS, n))))
end

local function step(delta)
    setValue(value() + delta)
    box:ClearFocus()
end

local function wheel(_, delta) step(delta > 0 and 1 or -1) end

local function arrow(parent, kind)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(ARROW_W, BOX_H)
    b:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. kind .. "Page-Up")
    b:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. kind .. "Page-Down")
    b:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. kind .. "Page-Disabled")
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    b:SetScript("OnClick", function() step(kind == "Next" and 1 or -1) end)
    b:EnableMouseWheel(true)
    b:SetScript("OnMouseWheel", wheel)
    return b
end

local function tooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Add to queue")
    GameTooltip:AddLine("Queue " .. value() .. " crafts. The tracker lists what they still need.", 1, 1, 1, true)
    GameTooltip:Show()
end

local function add()
    local form = ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm
    local info = form and form.currentRecipeInfo
    if not (info and ns.queue) then return end
    ns.queue:Add(UnitGUID("player"), info.recipeID, value(), time())
    box:ClearFocus()
    ns.Refresh()
end

local function create(form)
    row = CreateFrame("Frame", nil, form)
    row:SetSize(ARROW_W + ARROW_GAP + BOX_W + ARROW_GAP + ARROW_W + 8 + BUTTON_W, BOX_H)
    row:SetPoint("BOTTOMLEFT", form, "BOTTOMLEFT", EDGE_X, EDGE_Y)

    minus = arrow(row, "Prev")
    minus:SetPoint("LEFT", 0, 0)
    box = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    box:SetSize(BOX_W, BOX_H)
    box:SetPoint("LEFT", minus, "RIGHT", ARROW_GAP + 6, 0)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(4)
    box:SetJustifyH("CENTER")
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", wheel)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEditFocusLost", function() setValue(value()) end)
    plus = arrow(row, "Next")
    plus:SetPoint("LEFT", box, "RIGHT", ARROW_GAP, 0)

    button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    button:SetSize(BUTTON_W, BOX_H)
    button:SetPoint("LEFT", plus, "RIGHT", 8, 0)
    button:SetText("Add to queue")
    button:SetScript("OnClick", add)
    button:SetScript("OnEnter", tooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function QueueUI.Update()
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    local form = page and page.SchematicForm
    if not form then return end
    -- Recipe and form state only: the queue works with "Show reagent prices" off too.
    local show = form:IsVisible() and ns.Reagents and ns.Reagents.CanQueue(form)
    if not show then
        if row then row:Hide() end
        shownRecipe = nil
        return
    end
    if not row then create(form) end
    row:Show()
    local id = form.currentRecipeInfo.recipeID
    if id ~= shownRecipe then
        shownRecipe = id
        setValue(ns.Reagents.Crafts())
    end
end

ns.OnRefresh(QueueUI.Update)
