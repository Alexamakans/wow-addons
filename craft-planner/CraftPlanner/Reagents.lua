-- Reagents: prices, buy/craft toggles, sub-reagent rows and a totals line in the profession
-- window's reagent list. Blizzard's basic reagent slots are re-anchored into one column after
-- every SchematicForm:Init; everything else drawn here is our own frames, parented to the form.
local _, ns = ...

local Reagents = {}
ns.Reagents = Reagents

local INDENT, ICON, ROW_H, SLOT_GAP, TOGGLE = 14, 14, 22, 5, 16
local TOTALS_H = 28
-- Forever (Camelot) geometry, from Blizzard_ProfessionsCrafting.lua (GetSchematicWidth: 360)
-- and Blizzard_ProfessionsRecipeSchematicFormOverride.lua (REAGENT_SLOT_WIDTH: 160). The
-- slots start 28 px into the form: OutputIcon at x 28, Description 1 px left of it, the
-- Reagents container on Description's left edge and the slots 1 px inside it.
local FORM_W, SLOT_X = 360, 28
local RIGHT_PAD = 8 -- kept clear at the form's right edge (its inset border)
local COLUMN_W = FORM_W - RIGHT_PAD - SLOT_X -- 324: slot, gap and price column
local MIN_PRICE_W = 100 -- narrower than this and the prices go inside Blizzard's grid
local GRID_TEXT_X = 46 -- where Blizzard's slot Name starts (ProfessionsReagentSlotBaseTemplate)
local OPTIONAL_GAP = 20 -- OptionalReagents sits 20 px under Reagents in Blizzard's XML
local GREY, GOLD = "|cff808080", "|cffffd100"
local BUY_ICON = "Interface\\Icons\\INV_Misc_Coin_01"
local CRAFT_ICON = "Interface\\Icons\\Trade_BlackSmithing"

-- Pure helpers (tested offline) ---------------------------------------------------------

-- Plan rows keyed by reagentSlotSchematic.slotIndex. plan rows come from
-- ns.RecipeSlots(schematic), which keeps a subset of the schematic's slots in order; running
-- it on one slot at a time reuses its exact filter. Also returns the rows no slot index claimed.
function Reagents.RowsBySlot(schematic, rows)
    local bySlot, used, k = {}, {}, 0
    for i, rss in ipairs(schematic and schematic.reagentSlotSchematics or {}) do
        if #ns.RecipeSlots({ reagentSlotSchematics = { rss } }) == 1 then
            k = k + 1
            if rows[k] then
                bySlot[rss.slotIndex or i] = rows[k]
                used[k] = true
            end
        end
    end
    local rest = {}
    for i, row in ipairs(rows) do
        if not used[i] then rest[#rest + 1] = row end
    end
    return bySlot, rest
end

-- Every node under `node`, depth first, in display order.
function Reagents.Flatten(node, out)
    out = out or {}
    if node.mode == "craft" then
        for _, child in ipairs(node.children or {}) do
            out[#out + 1] = child
            Reagents.Flatten(child, out)
        end
    end
    return out
end

-- Which entries fit in `avail` px. entries[i] = { h = px, sub = bool }; non-sub entries
-- (Blizzard's slots) always show. When sub-rows don't all fit, the first ones that do are
-- kept and the rest are hidden; `cut` is the index of the first hidden one, where a single
-- "+n more" row of height moreH goes. nil when the slots alone don't fit.
function Reagents.Fit(entries, avail, moreH)
    local total, fixed = 0, 0
    for _, e in ipairs(entries) do
        total = total + e.h
        if not e.sub then fixed = fixed + e.h end
    end
    if fixed > avail then return nil end
    local shown = {}
    if total <= avail then
        for i in ipairs(entries) do shown[i] = true end
        return shown, nil
    end
    local budget, used, cut = avail - fixed - moreH, 0, nil
    for i, e in ipairs(entries) do
        if not e.sub then
            shown[i] = true
        elseif not cut and used + e.h <= budget then
            shown[i] = true
            used = used + e.h
        else
            shown[i] = false
            cut = cut or i
        end
    end
    return shown, cut
end

-- Whole amounts as is, others with one decimal.
function Reagents.Amount(x)
    if x == math.floor(x) then return tostring(x) end
    return ("%.1f"):format(x)
end

-- Everything below needs the client. ----------------------------------------------------

local function money(copper)
    if copper == nil then return "?" end
    return GetMoneyString(math.floor(copper + 0.5), true, nil, true)
end

local function priceText(node)
    return ("%s × %s = %s"):format(Reagents.Amount(node.amount), money(node.unit), money(node.cost))
end

-- Item names load asynchronously; a missing one is requested and the window redrawn when it arrives.
local pendingItems = {}

local function itemName(itemID)
    local name = itemID and C_Item.GetItemNameByID(itemID)
    if not name and itemID then
        pendingItems[itemID] = true
        C_Item.RequestLoadItemDataByID(itemID)
    end
    return name or "?"
end

local function recipeName(recipe)
    local info = C_TradeSkillUI.GetRecipeInfo(recipe.recipeID)
    return (info and info.name) or itemName(recipe.output)
end

local listeners = {}

-- fn(node, topRecipeID, crafts, plan, ctx) runs when a reagent slot, its price overlay or a
-- sub-row is clicked and this character knows a recipe for it (set to craft or buy); plan
-- and ctx are the open recipe's, for Plan.CraftsFor.
function Reagents.OnRowClick(fn)
    listeners[#listeners + 1] = fn
end

local function page()
    return ProfessionsFrame and ProfessionsFrame.CraftingPage
end

local craftsOverride

-- fn() -> crafts|nil: an amount that wins over the box while it returns one (Nav's crumb
-- amount, which Blizzard's box may have clamped or disabled).
function Reagents.SetCraftsOverride(fn)
    craftsOverride = fn
end

-- The crafts to plan for: the override if it has one, else Blizzard's craft-count box, at least 1.
function Reagents.Crafts()
    local n = craftsOverride and craftsOverride()
    if n then return n end
    local p = page()
    local box = p and p.CreateMultipleInputBox
    n = box and box.GetValue and box:GetValue()
    return math.max(1, tonumber(n) or 1)
end

local currentRecipeID, currentPlan, currentCtx

-- Whether clicking the node opens its recipe.
local function navigable(node)
    return node ~= nil and node.recipe ~= nil and node.mine == true
end

local function rowClicked(node)
    if not navigable(node) then return end
    local crafts = Reagents.Crafts()
    for _, fn in ipairs(listeners) do fn(node, currentRecipeID, crafts, currentPlan, currentCtx) end
end

local function ctx(output)
    return {
        buy = function(id) return AuctionValueAPI and AuctionValueAPI.UnitCost(id, ns.settings.source) end,
        have = function(id) return C_Item.GetItemCount(id) end,
        recipeFor = function(id) return ns.recipes:For(id, ns.Group(), UnitGUID("player")) end,
        isCraft = function(id) return ns.recipes:IsCraft(id) end,
        output = output,
    }
end

-- Frames ------------------------------------------------------------------------------

-- Blizzard's slot buttons -> the node drawn for them. Blizzard replaces the buttons' OnClick
-- on every Init but never sets OnMouseUp, so that is hooked once per button.
local slotNodes = setmetatable({}, { __mode = "k" })
local hookedButtons = setmetatable({}, { __mode = "k" })

local function slotMouseUp(button, mouse)
    if mouse ~= "LeftButton" or IsModifiedClick() or not button:IsMouseOver() then return end
    rowClicked(slotNodes[button])
end

local function hookSlot(slot, node)
    local button = slot.Button
    if not button then return end
    slotNodes[button] = node
    if not hookedButtons[button] then
        hookedButtons[button] = true
        button:HookScript("OnMouseUp", slotMouseUp)
    end
end

local function hideTooltip() GameTooltip:Hide() end

local function toggleOnEnter(self)
    local node = self.node
    if not node then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if node.mode == "craft" then
        GameTooltip:SetText("Craft (" .. recipeName(node.recipe) .. ")")
        GameTooltip:AddLine("Click to buy it instead.", 0.6, 0.6, 0.6)
    else
        GameTooltip:SetText("Buy")
        GameTooltip:AddLine("Click to craft it instead.", 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

local function toggleOnClick(self)
    local node = self.node
    if not (node and node.itemID and ns.recipes) then return end
    ns.recipes:SetCraft(node.itemID, not ns.recipes:IsCraft(node.itemID))
    ns.Refresh()
end

local function createToggle(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(TOGGLE, TOGGLE)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnEnter", toggleOnEnter)
    b:SetScript("OnLeave", hideTooltip)
    b:SetScript("OnClick", toggleOnClick)
    return b
end

local function setToggle(toggle, node)
    toggle.node = node
    toggle:SetShown(node.canCraft == true)
    toggle.icon:SetTexture(node.mode == "craft" and CRAFT_ICON or BUY_ICON)
end

-- Price overlay for a Blizzard slot: toggle, then "need × unit", "= cost" and the crafter,
-- one line each (placed by drawOverlay).
local function setupOverlay(f)
    f.toggle = createToggle(f)
    f.toggle:SetPoint("LEFT", 0, 0)
    f.price = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.price:SetJustifyH("LEFT")
    f.price:SetWordWrap(false)
    f.cost = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.cost:SetPoint("TOPLEFT", f.price, "BOTTOMLEFT", 0, -2)
    f.cost:SetJustifyH("LEFT")
    f.cost:SetWordWrap(false)
    f.crafter = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.crafter:SetPoint("TOPLEFT", f.cost, "BOTTOMLEFT", 0, -2)
    f.crafter:SetJustifyH("LEFT")
    f.crafter:SetWordWrap(false)
    f:SetScript("OnMouseUp", function(self) rowClicked(self.node) end)
end

-- Compact sub-reagent row: indent, icon, name (+ crafter), toggle and price in the price column.
local function setupRow(f)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(ICON, ICON)
    f.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.name:SetPoint("LEFT", f.icon, "RIGHT", 3, 0)
    f.name:SetJustifyH("LEFT")
    f.name:SetWordWrap(false)
    f.toggle = createToggle(f)
    f.price = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.price:SetJustifyH("LEFT")
    f.price:SetWordWrap(false)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
        local node = self.node
        if not (node and node.itemID) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(node.itemID)
        if node.crafter and not node.mine then
            GameTooltip:AddLine(node.crafter .. " crafts", 0.5, 0.5, 0.5)
        end
        if navigable(node) then GameTooltip:AddLine("Click to open its recipe.", 0.6, 0.6, 0.6) end
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", hideTooltip)
    f:SetScript("OnMouseUp", function(self) rowClicked(self.node) end)
end

local overlays, rows, moreRow, totals

local function ensureFrames(form)
    if overlays then return end
    overlays = CreateFramePool("Button", form, nil, nil, false, setupOverlay)
    rows = CreateFramePool("Button", form, nil, nil, false, setupRow)

    moreRow = CreateFrame("Button", nil, form)
    moreRow:SetHeight(ROW_H)
    moreRow.text = moreRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    moreRow.text:SetPoint("LEFT", INDENT, 0)
    moreRow:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.text:GetText())
        for _, node in ipairs(self.hidden or {}) do
            GameTooltip:AddDoubleLine(("  "):rep(node.depth - 1) .. itemName(node.itemID), priceText(node), 1, 1, 1, 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    moreRow:SetScript("OnLeave", hideTooltip)

    totals = CreateFrame("Frame", nil, form)
    totals:SetHeight(TOTALS_H)
    totals.line1 = totals:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    totals.line1:SetPoint("TOPLEFT", 0, 0)
    totals.line1:SetPoint("TOPRIGHT", 0, 0)
    totals.line1:SetJustifyH("LEFT")
    totals.line1:SetWordWrap(false)
    totals.line2 = totals:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    totals.line2:SetPoint("TOPLEFT", totals.line1, "BOTTOMLEFT", 0, -3)
    totals.line2:SetPoint("TOPRIGHT", totals.line1, "BOTTOMRIGHT", 0, -3)
    totals.line2:SetJustifyH("LEFT")
    totals.line2:SetWordWrap(false)
end

local function releaseFrames()
    wipe(slotNodes)
    if not overlays then return end
    overlays:ReleaseAll()
    rows:ReleaseAll()
    moreRow:Hide()
    moreRow:ClearAllPoints()
    totals:Hide()
    totals:ClearAllPoints()
end

-- Price overlay for a Blizzard slot. In our column (priceW given) it sits to the right of
-- the slot, priceW wide: "need × unit", "= cost" and the crafter on three lines. In
-- Blizzard's grid (priceW nil) it is one line along the slot's bottom, under its name: the
-- cost only. Every line is cut to the overlay's width, never wrapped.
local function drawOverlay(slot, node, priceW)
    local f = overlays:Acquire()
    local textW
    f.price:ClearAllPoints()
    if priceW then
        f:SetSize(priceW, slot:GetHeight())
        f:SetPoint("LEFT", slot, "RIGHT", 2, 0)
        f.price:SetPoint("TOPLEFT", TOGGLE + 2, -8)
        textW = priceW - TOGGLE - 2
        f.price:SetText(Reagents.Amount(node.amount) .. " × " .. money(node.unit))
        f.cost:SetText("= " .. money(node.cost))
        f.crafter:SetText((node.crafter and not node.mine) and (GREY .. node.crafter .. " crafts|r") or "")
    else
        local w = math.max(TOGGLE + 2, slot:GetWidth() - GRID_TEXT_X - 2)
        f:SetSize(w, TOGGLE)
        f:SetPoint("BOTTOMLEFT", slot, "BOTTOMLEFT", GRID_TEXT_X, 1)
        f.price:SetPoint("LEFT", TOGGLE + 2, 0)
        textW = w - TOGGLE - 2
        f.price:SetText(money(node.cost))
        f.cost:SetText("")
        f.crafter:SetText("")
    end
    f.price:SetWidth(textW)
    f.cost:SetWidth(textW)
    f.crafter:SetWidth(textW)
    f:SetFrameLevel(slot:GetFrameLevel() + 2)
    f.node = node
    setToggle(f.toggle, node)
    f:EnableMouse(navigable(node))
    f:Show()
end

local function drawRow(node, prev, slotW, priceW)
    local f = rows:Acquire()
    f:SetSize(slotW + 2 + priceW, ROW_H)
    f:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, 0)
    f.node = node
    local indent = INDENT * (node.depth - 1)
    f.icon:SetPoint("LEFT", indent, 0)
    f.icon:SetTexture(node.itemID and C_Item.GetItemIconByID(node.itemID) or 134400) -- 134400: question mark
    f.name:SetWidth(math.max(20, slotW - indent - ICON - 6))
    local name = itemName(node.itemID)
    if node.crafter and not node.mine then name = name .. " " .. GREY .. node.crafter .. " crafts|r" end
    f.name:SetText(name)
    f.toggle:SetPoint("LEFT", slotW + 2, 0)
    setToggle(f.toggle, node)
    f.price:SetPoint("LEFT", slotW + 2 + TOGGLE + 2, 0)
    f.price:SetWidth(priceW - TOGGLE - 2)
    f.price:SetText(priceText(node))
    f:Show()
    return f
end

-- Totals under `anchor`, x px right of its left edge (lined up with the slots).
local function drawTotals(anchor, x, width, plan, c, schematic)
    local n = Reagents.Crafts()
    local cost = plan.cost and plan.cost * n
    local toBuy = ns.Plan.ToBuy(c, plan, n)
    local price = AuctionValueAPI and schematic.outputItemID
        and AuctionValueAPI.Price(schematic.outputItemID, ns.settings.source)
    local unitValue = ns.Plan.Value(price, schematic.quantityMin or 1, schematic.quantityMax or schematic.quantityMin or 1)
    local value = unitValue and unitValue * n
    local profit
    if cost == nil or value == nil then
        profit = GREY .. "incomplete|r"
    elseif value - cost < 0 then
        profit = "|cffff4040-" .. money(cost - value) .. "|r"
    else
        profit = money(value - cost)
    end
    local label = function(s) return GOLD .. s .. "|r " end
    local head = n > 1 and (GOLD .. "×" .. n .. "|r   ") or ""
    totals.line1:SetText(head .. label("Cost") .. money(cost) .. "    " .. label("To buy") .. money(toBuy))
    totals.line2:SetText(label("Value") .. money(value) .. "    " .. label("Profit") .. profit)
    totals:SetWidth(width)
    totals:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, -6)
    totals:Show()
end

-- Layout --------------------------------------------------------------------------------

local anchored = false -- true while Blizzard's basic slots are in our column
local optionalMoved = false -- true while OptionalReagents hangs under our totals

local function basicSlots(form)
    return form:GetSlotsByReagentType(Enum.CraftingReagentType.Basic) or {}
end

-- Blizzard's slots back in its own grid: the same call Init makes, which also re-lays out
-- form.Reagents.
local function regrid(form)
    if not anchored then return end
    anchored = false
    local slots = form:GetSlotsByReagentType(Enum.CraftingReagentType.Basic)
    if slots then
        Professions.LayoutReagentSlots(slots, form.Reagents, 5, -5, form.isRecraft and 3 or 4,
            GridLayoutMixin.Direction.TopLeftToBottomRightVertical)
    end
end

-- OptionalReagents under our totals, so it clears the column and its sub-rows.
local function moveOptional(form)
    local opt = form.OptionalReagents
    if not opt then return end
    opt:ClearAllPoints()
    opt:SetPoint("TOPLEFT", totals, "BOTTOMLEFT", -1, -OPTIONAL_GAP)
    optionalMoved = true
end

-- OptionalReagents back on Blizzard's XML anchor.
local function restoreOptional(form)
    if not optionalMoved then return end
    optionalMoved = false
    local opt = form.OptionalReagents
    if not opt then return end
    opt:ClearAllPoints()
    opt:SetPoint("TOPLEFT", form.Reagents, "BOTTOMLEFT", 0, -OPTIONAL_GAP)
end

-- Our frames hidden and Blizzard's layout back.
local function restore(form)
    restoreOptional(form)
    releaseFrames()
    regrid(form)
end

local function shouldDraw(form)
    local info = form.currentRecipeInfo
    local schematic = form.recipeSchematic
    if not (ns.settings and ns.settings.prices and ns.recipes and info and schematic) then return false end
    if form.isRecraft or info.isRecraft then return false end
    if schematic.recipeType == Enum.TradeskillRecipeType.Salvage then return false end
    if not (Professions.InLocalCraftingMode and Professions.InLocalCraftingMode()) then return false end
    if ProfessionsUtil and ProfessionsUtil.IsCraftingMinimized and ProfessionsUtil.IsCraftingMinimized() then
        return false
    end
    return #basicSlots(form) > 0 and form.Reagents ~= nil
end

-- Vertical space for the column: from the first slot's top (20 px under form.Reagents' top)
-- down to the Create button, less the totals line and the optional reagents under it.
local function available(form)
    local p = page()
    local top = form.Reagents:GetTop()
    local bottom = p and p.CreateButton and p.CreateButton:GetTop()
    if not (top and bottom) then return math.huge end
    local avail = top - 20 - bottom - 6 - TOTALS_H - 4
    local opt = form.OptionalReagents
    if opt and opt:IsShown() then avail = avail - (opt:GetHeight() or 0) - OPTIONAL_GAP end
    return avail
end

-- Width from the slots' left edge to just inside the form's right edge.
local function columnWidth(form)
    local right, left = form:GetRight(), form.Reagents:GetLeft()
    if not (right and left) then return COLUMN_W end
    return math.floor(right - RIGHT_PAD - (left + 1))
end

-- The single column: each slot, its sub-rows, `+n more…` where they are cut. Returns the last frame.
local function drawColumn(form, entries, shown, cut, slotW, priceW)
    local hidden = {}
    local prev
    for i, e in ipairs(entries) do
        if i == cut then
            moreRow:SetWidth(slotW + 2 + priceW)
            moreRow:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, 0)
            moreRow:Show()
            prev = moreRow
        end
        if e.slot then
            e.slot:ClearAllPoints()
            if prev then
                e.slot:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -SLOT_GAP)
            else
                e.slot:SetPoint("TOPLEFT", form.Reagents, "TOPLEFT", 1, -20)
            end
            prev = e.slot
            if e.node then drawOverlay(e.slot, e.node, priceW) end
        elseif shown[i] then
            prev = drawRow(e.node, prev, slotW, priceW)
        else
            hidden[#hidden + 1] = e.node
        end
    end
    anchored = true
    moreRow.hidden = hidden
    moreRow.text:SetText(GREY .. "+" .. #hidden .. " more…|r")
    return prev
end

-- schematic: the live GetRecipeSchematic of the open recipe (the store is only used deeper down).
local function draw(form, schematic)
    ensureFrames(form)
    releaseFrames()
    currentRecipeID = form.currentRecipeInfo.recipeID
    local c = ctx(schematic.outputItemID)
    local plan = ns.Plan.Build(c, ns.RecipeSlots(schematic))
    currentPlan, currentCtx = plan, c
    local bySlot, rest = Reagents.RowsBySlot(schematic, plan.rows)

    -- The column, top to bottom: each slot, then its sub-rows; then plan rows without a slot.
    local slots = basicSlots(form)
    local entries = {}
    for i, slot in ipairs(slots) do
        local rss = slot:GetReagentSlotSchematic()
        local node = rss and bySlot[rss.slotIndex]
        entries[#entries + 1] = { slot = slot, node = node, h = slot:GetHeight() + (i > 1 and SLOT_GAP or 0) }
        if node then hookSlot(slot, node) end
        if node then
            for _, child in ipairs(Reagents.Flatten(node)) do
                entries[#entries + 1] = { node = child, sub = true, h = ROW_H }
            end
        end
    end
    for _, node in ipairs(rest) do
        entries[#entries + 1] = { node = node, sub = true, h = ROW_H }
        for _, child in ipairs(Reagents.Flatten(node)) do
            entries[#entries + 1] = { node = child, sub = true, h = ROW_H }
        end
    end

    local slotW = slots[1]:GetWidth()
    local colW = columnWidth(form)
    local priceW = colW - slotW - 2
    local shown, cut
    if priceW >= MIN_PRICE_W then shown, cut = Reagents.Fit(entries, available(form), ROW_H) end
    local last, x = nil, 0
    if shown then
        last = drawColumn(form, entries, shown, cut, slotW, priceW)
        -- Blizzard sizes Reagents to its slots; after moving them it must measure again.
        if form.Reagents.Layout then form.Reagents:Layout() end
    else
        -- Too tall or too narrow for the column: Blizzard's grid, prices inside the slots,
        -- no sub-rows.
        regrid(form)
        for _, e in ipairs(entries) do
            if e.slot and e.node then drawOverlay(e.slot, e.node, nil) end
        end
        last, x = form.Reagents, 1
    end
    drawTotals(last, x, colW, plan, c, schematic)
    moveOptional(form)
end

local function redraw(form)
    local schematic = shouldDraw(form) and C_TradeSkillUI.GetRecipeSchematic(form.currentRecipeInfo.recipeID, false)
    if schematic then draw(form, schematic) else restore(form) end
end

-- Install -------------------------------------------------------------------------------

local PROFESSIONS = "Blizzard_Professions"
local installed

local function install()
    local p = page()
    local form = p and p.SchematicForm
    if installed or not form then return end
    installed = true
    hooksecurefunc(form, "Init", function(self)
        -- With a recipe, Init has just put the slots back into Blizzard's grid.
        if self.currentRecipeInfo then anchored = false end
        redraw(self)
    end)
    if p.CreateMultipleInputBox then p.CreateMultipleInputBox:HookScript("OnTextChanged", ns.Refresh) end
    ns.OnRefresh(function()
        if form:IsVisible() then redraw(form) end
    end)
end

ns.OnLoaded(function()
    if AuctionValueAPI and AuctionValueAPI.OnChange then AuctionValueAPI.OnChange(ns.Refresh) end
    if C_AddOns.IsAddOnLoaded(PROFESSIONS) then install() end
end)

ns.On("ADDON_LOADED", function(name)
    if name == PROFESSIONS and ns.settings then install() end
end)

ns.On("BAG_UPDATE_DELAYED", ns.Refresh)

ns.On("ITEM_DATA_LOAD_RESULT", function(itemID)
    if pendingItems[itemID] then
        pendingItems[itemID] = nil
        ns.Refresh()
    end
end)
