-- Reagents: prices, buy/craft toggles, sub-reagent rows and a totals line in the profession
-- window's reagent list. Blizzard's basic reagent slots are re-anchored into one column after
-- every SchematicForm:Init; everything else drawn here is our own frames, parented to the form.
local _, ns = ...

local Reagents = {}
ns.Reagents = Reagents

local INDENT, ICON, ROW_H, SLOT_GAP, TOGGLE = 14, 14, 22, 5, 16
local PRICE_W = 160 -- the price column to the right of Blizzard's slots
local TOTALS_H = 28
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
-- "+n more" row of height moreH goes.
function Reagents.Fit(entries, avail, moreH)
    local total, fixed = 0, 0
    for _, e in ipairs(entries) do
        total = total + e.h
        if not e.sub then fixed = fixed + e.h end
    end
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

-- fn(node, topRecipeID, crafts) runs when a row or sub-row set to craft is clicked.
function Reagents.OnRowClick(fn)
    listeners[#listeners + 1] = fn
end

local function page()
    return ProfessionsFrame and ProfessionsFrame.CraftingPage
end

-- The amount in Blizzard's craft-count box, at least 1.
function Reagents.Crafts()
    local p = page()
    local box = p and p.CreateMultipleInputBox
    local n = box and box:GetValue()
    return math.max(1, tonumber(n) or 1)
end

local currentRecipeID

local function rowClicked(node)
    if not (node and node.mode == "craft") then return end
    local crafts = Reagents.Crafts()
    for _, fn in ipairs(listeners) do fn(node, currentRecipeID, crafts) end
end

local function ctx()
    return {
        buy = function(id) return AuctionValueAPI and AuctionValueAPI.UnitCost(id, ns.settings.source) end,
        have = function(id) return C_Item.GetItemCount(id) end,
        recipeFor = function(id) return ns.recipes:For(id, ns.Group(), UnitGUID("player")) end,
        isCraft = function(id) return ns.recipes:IsCraft(id) end,
    }
end

-- Frames ------------------------------------------------------------------------------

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

-- Price overlay to the right of a Blizzard slot: toggle, "need × unit = cost", crafter.
local function setupOverlay(f)
    f.toggle = createToggle(f)
    f.toggle:SetPoint("LEFT", 0, 0)
    f.price = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.price:SetPoint("LEFT", TOGGLE + 2, 0)
    f.price:SetJustifyH("LEFT")
    f.crafter = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.crafter:SetPoint("TOPLEFT", f.price, "BOTTOMLEFT", 0, -2)
    f.crafter:SetJustifyH("LEFT")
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
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
        local node = self.node
        if not (node and node.itemID) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(node.itemID)
        if node.crafter and not node.mine then
            GameTooltip:AddLine(node.crafter .. " crafts", 0.5, 0.5, 0.5)
        end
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
    totals.line1:SetJustifyH("LEFT")
    totals.line2 = totals:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    totals.line2:SetPoint("TOPLEFT", totals.line1, "BOTTOMLEFT", 0, -3)
    totals.line2:SetJustifyH("LEFT")
end

local function releaseFrames()
    if not overlays then return end
    overlays:ReleaseAll()
    rows:ReleaseAll()
    moreRow:Hide()
    moreRow:ClearAllPoints()
    totals:Hide()
    totals:ClearAllPoints()
end

local function drawOverlay(slot, node)
    local f = overlays:Acquire()
    f:SetSize(PRICE_W, slot:GetHeight())
    f:SetPoint("LEFT", slot, "RIGHT", 2, 0)
    f.node = node
    setToggle(f.toggle, node)
    f.price:SetText(priceText(node))
    f.crafter:SetText((node.crafter and not node.mine) and (GREY .. node.crafter .. " crafts|r") or "")
    f:EnableMouse(node.mode == "craft")
    f:Show()
end

local function drawRow(node, prev, slotW)
    local f = rows:Acquire()
    f:SetSize(slotW + PRICE_W, ROW_H)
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
    f.price:SetText(priceText(node))
    f:Show()
    return f
end

local function drawTotals(prev, width, plan, c, schematic)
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
    totals:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -6)
    totals:Show()
end

-- Layout --------------------------------------------------------------------------------

local anchored = false -- true while Blizzard's basic slots are in our column

local function basicSlots(form)
    return form:GetSlotsByReagentType(Enum.CraftingReagentType.Basic) or {}
end

-- Our frames hidden and, if we moved them, Blizzard's slots back in its own grid (the same
-- call Init makes).
local function restore(form)
    releaseFrames()
    if not anchored then return end
    anchored = false
    local slots = form:GetSlotsByReagentType(Enum.CraftingReagentType.Basic)
    if slots then
        Professions.LayoutReagentSlots(slots, form.Reagents, 5, -5, form.isRecraft and 3 or 4,
            GridLayoutMixin.Direction.TopLeftToBottomRightVertical)
    end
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
    return #basicSlots(form) > 0
end

-- Vertical space for the column: from the first slot's top (20 px under form.Reagents' top)
-- down to the Create button, less the totals line.
local function available(form)
    local p = page()
    local top = form.Reagents:GetTop()
    local bottom = p and p.CreateButton and p.CreateButton:GetTop()
    if not (top and bottom) then return math.huge end
    return top - 20 - bottom - 6 - TOTALS_H - 4
end

-- schematic: the live GetRecipeSchematic of the open recipe (the store is only used deeper down).
local function draw(form, schematic)
    ensureFrames(form)
    releaseFrames()
    currentRecipeID = form.currentRecipeInfo.recipeID
    local c = ctx()
    local plan = ns.Plan.Build(c, ns.RecipeSlots(schematic))
    local bySlot, rest = Reagents.RowsBySlot(schematic, plan.rows)

    -- The column, top to bottom: each slot, then its sub-rows; then plan rows without a slot.
    local slots = basicSlots(form)
    local entries = {}
    for i, slot in ipairs(slots) do
        local rss = slot:GetReagentSlotSchematic()
        local node = rss and bySlot[rss.slotIndex]
        entries[#entries + 1] = { slot = slot, node = node, h = slot:GetHeight() + (i > 1 and SLOT_GAP or 0) }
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

    local shown, cut = Reagents.Fit(entries, available(form), ROW_H)
    local slotW = slots[1]:GetWidth()
    local hidden = {}
    local prev
    for i, e in ipairs(entries) do
        if i == cut then
            moreRow:SetWidth(slotW + PRICE_W)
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
            if e.node then drawOverlay(e.slot, e.node) end
        elseif shown[i] then
            prev = drawRow(e.node, prev, slotW)
        else
            hidden[#hidden + 1] = e.node
        end
    end
    anchored = true
    moreRow.hidden = hidden
    moreRow.text:SetText(GREY .. "+" .. #hidden .. " more…|r")
    drawTotals(prev, slotW + PRICE_W, plan, c, schematic)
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
