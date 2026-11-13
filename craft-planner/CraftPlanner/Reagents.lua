-- Reagents: prices, buy/craft toggles, a collapsible tree of sub-reagent rows and a totals line
-- in the profession window's reagent list. After every SchematicForm:Init, Blizzard's basic
-- reagent slots and the optional and finishing containers are moved into one scrolling column
-- (ns.Pane); everything else drawn here is our own frames.
local _, ns = ...

local Reagents = {}
ns.Reagents = Reagents

local INDENT, ICON, ROW_H, SLOT_GAP, TOGGLE, ARROW = 14, 14, 22, 5, 16, 12
local TOTALS_LINE = 14 -- one row of the totals table
local TOTALS_COL_W = 112 -- each money column, right-aligned, next to the labels
local TOTALS_LABEL_W = 56 -- the "Cost" / "Value" / "Profit" / "To buy" column
local TOTALS_GAP = 6 -- the totals line's bottom above the Create button's top
-- Forever (Camelot) geometry, from Blizzard_ProfessionsCrafting.lua (GetSchematicWidth: 360)
-- and Blizzard_ProfessionsRecipeSchematicFormOverride.lua (REAGENT_SLOT_WIDTH: 160). The
-- slots start 28 px into the form: OutputIcon at x 28, Description 1 px left of it, the
-- Reagents container on Description's left edge and the slots 1 px inside it.
local FORM_W, SLOT_X = 360, 28
local RIGHT_PAD = 8 -- kept clear at the form's right edge (its inset border)
local COLUMN_W = FORM_W - RIGHT_PAD - SLOT_X -- 324: slot, gap and price column
local OPTIONAL_GAP = 20 -- OptionalReagents sits 20 px under Reagents in Blizzard's XML
local PRICE_X = ARROW + 1 + TOGGLE + 2 -- an overlay's text, right of its fold arrow and toggle
local GREY, GOLD = "|cff808080", "|cffffd100"
local GREEN, RED = "|cff40ff40", "|cffff4040"
local BUY_ICON = "Interface\\Icons\\INV_Misc_Coin_01"
local CRAFT_ICON = "Interface\\Icons\\Trade_BlackSmithing"
local ARROW_ICON = "Interface\\ChatFrame\\ChatFrameExpandArrow" -- points right; turned down when open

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
        costFor = function(id, n) return AuctionValueAPI and AuctionValueAPI.CostFor and AuctionValueAPI.CostFor(id, n) end,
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

-- Fold arrow of a crafted node: ▸ folded, ▾ open. Clicking it opens or folds the node.
local function arrowOnClick(self)
    local node = self.node
    if not (node and node.itemID and ns.recipes) then return end
    ns.recipes:SetOpen(node.itemID, self.state == "closed")
    ns.Refresh()
end

local function arrowOnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.state == "closed" and "Show its reagents" or "Hide its reagents")
    GameTooltip:Show()
end

local function setArrowTexture(texture, state)
    texture:SetTexture(ARROW_ICON)
    texture:SetRotation(state == "open" and -math.pi / 2 or 0)
end

local function createArrow(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(ARROW, ARROW)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnEnter", arrowOnEnter)
    b:SetScript("OnLeave", hideTooltip)
    b:SetScript("OnClick", arrowOnClick)
    return b
end

-- state: "open", "closed" or nil (no arrow: the node isn't crafted).
local function setArrow(arrow, node, state)
    arrow.node, arrow.state = node, state
    arrow:SetShown(state ~= nil)
    if state then setArrowTexture(arrow.icon, state) end
end

-- List mode: the overlay shows the node's whole subtree, one line per node, two spaces per depth.
local function overlayOnEnter(self)
    local node = self.node
    if not (node and ns.settings.display == "list" and node.mode == "craft") then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(itemName(node.itemID))
    local all = Reagents.Flatten(node)
    local depth = { [node] = 0 }
    local function mark(n)
        if n.mode == "craft" then
            for _, child in ipairs(n.children or {}) do depth[child] = depth[n] + 1 end
        end
    end
    mark(node)
    for _, n in ipairs(all) do
        mark(n)
        GameTooltip:AddLine(("  "):rep(depth[n]) .. itemName(n.itemID) .. "  " .. priceText(n), 1, 1, 1)
    end
    GameTooltip:Show()
end

-- Price overlay for a Blizzard slot: fold arrow, toggle, then "need × unit", "= cost" and the
-- crafter, one line each.
local function setupOverlay(f)
    f.arrow = createArrow(f)
    f.arrow:SetPoint("LEFT", 0, 0)
    f.toggle = createToggle(f)
    f.toggle:SetPoint("LEFT", ARROW + 1, 0)
    f.price = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.price:SetPoint("TOPLEFT", PRICE_X, -8)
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
    f:SetScript("OnEnter", overlayOnEnter)
    f:SetScript("OnLeave", hideTooltip)
end

-- Compact sub-reagent row: indent, fold arrow, icon, name (+ crafter), toggle and price in the
-- price column.
local function setupRow(f)
    f.arrow = createArrow(f)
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

-- Summary row of a folded node: "▸ N reagents" and the node's cost. Clicking it opens the node.
local function setupSummary(f)
    f.arrow = f:CreateTexture(nil, "ARTWORK")
    f.arrow:SetSize(ARROW, ARROW)
    setArrowTexture(f.arrow, "closed")
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.text:SetPoint("LEFT", f.arrow, "RIGHT", 1, 0)
    f.text:SetJustifyH("LEFT")
    f.text:SetWordWrap(false)
    f.text:SetTextColor(0.6, 0.6, 0.6)
    f.price = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.price:SetJustifyH("LEFT")
    f.price:SetWordWrap(false)
    f:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
    f:GetHighlightTexture():SetAlpha(0.3)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Click to show its reagents.")
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", hideTooltip)
    f:SetScript("OnClick", function(self)
        local node = self.node
        if not (node and node.itemID and ns.recipes) then return end
        ns.recipes:SetOpen(node.itemID, true)
        ns.Refresh()
    end)
end

-- "To buy" header and item rows of list mode: icon, "name ×amount" and cost, no clicks.
local function setupBuy(f)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(ICON, ICON)
    f.icon:SetPoint("LEFT", 0, 0)
    f.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.name:SetJustifyH("LEFT")
    f.name:SetWordWrap(false)
    f.price = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.price:SetJustifyH("LEFT")
    f.price:SetWordWrap(false)
end

local pane, overlays, rows, summaries, buys, totals, totalsAnchor, foldToggle
local makeTotals -- defined with drawTotals below

local function isOpen(itemID) return ns.recipes:IsOpen(itemID) end

local function foldToggleOnClick(self)
    local plan = currentPlan
    if not (plan and ns.recipes) then return end
    local open = ns.Tree.FoldState(plan, isOpen) == "unfold"
    for _, id in ipairs(ns.Tree.Crafted(plan)) do ns.recipes:SetOpen(id, open) end
    ns.Refresh()
end

local function ensureFrames(form)
    if overlays then return end
    pane = ns.Pane.Get(form)
    overlays = CreateFramePool("Button", pane.child, nil, nil, false, setupOverlay)
    rows = CreateFramePool("Button", pane.child, nil, nil, false, setupRow)
    summaries = CreateFramePool("Button", pane.child, nil, nil, false, setupSummary)
    buys = CreateFramePool("Frame", pane.child, nil, nil, false, setupBuy)

    -- Its left edge 1 px inside form.Reagents' (in line with the slots), its bottom TOTALS_GAP
    -- above the Create button: the corner the totals line hangs from.
    totalsAnchor = CreateFrame("Frame", nil, form)

    totals = makeTotals(form)

    -- "Unfold all" / "Fold all", right after the "Reagents:" label's text.
    foldToggle = CreateFrame("Button", nil, form)
    foldToggle:SetHeight(16)
    foldToggle.text = foldToggle:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    foldToggle.text:SetPoint("LEFT", 0, 0)
    foldToggle.text:SetTextColor(0.6, 0.6, 0.6)
    foldToggle:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
    foldToggle:SetScript("OnLeave", function(self) self.text:SetTextColor(0.6, 0.6, 0.6) end)
    foldToggle:SetScript("OnClick", foldToggleOnClick)
    foldToggle:Hide()
end

local function releaseFrames()
    wipe(slotNodes)
    if not overlays then return end
    overlays:ReleaseAll()
    rows:ReleaseAll()
    summaries:ReleaseAll()
    buys:ReleaseAll()
    totals:Hide()
    totals:ClearAllPoints()
end

-- Price overlay for a Blizzard slot, to the right of it and priceW wide: "need × unit",
-- "= cost" and the crafter on three lines, cut to the overlay's width, never wrapped.
local function drawOverlay(slot, node, priceW, arrow)
    local f = overlays:Acquire()
    f:SetSize(priceW, slot:GetHeight())
    f:SetPoint("LEFT", slot, "RIGHT", 2, 0)
    local textW = math.max(1, priceW - PRICE_X)
    f.price:SetText(Reagents.Amount(node.amount) .. " × " .. money(node.unit))
    f.cost:SetText("= " .. money(node.cost))
    f.crafter:SetText((node.crafter and not node.mine) and (GREY .. node.crafter .. " crafts|r") or "")
    f.price:SetWidth(textW)
    f.cost:SetWidth(textW)
    f.crafter:SetWidth(textW)
    f:SetFrameLevel(slot:GetFrameLevel() + 2)
    f.node = node
    setArrow(f.arrow, node, arrow)
    setToggle(f.toggle, node)
    f:EnableMouse(navigable(node) or (ns.settings.display == "list" and node.mode == "craft"))
    f:Show()
end

-- The slot-entry seam: an entry frame is placed only through ClearAllPoints, SetPoint and
-- GetHeight, so our own slot rows could stand in for Blizzard's slots.
local function placeBelow(frame, prev, gap)
    frame:ClearAllPoints()
    if prev then
        frame:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -gap)
    else
        frame:SetPoint("TOPLEFT", pane.child, "TOPLEFT", 0, 0)
    end
end

local function drawRow(e, prev, slotW, priceW)
    local node = e.node
    local f = rows:Acquire()
    f:SetSize(slotW + 2 + priceW, ROW_H)
    placeBelow(f, prev, 0)
    f.node = node
    local indent = INDENT * e.level
    f.arrow:SetPoint("LEFT", indent, 0)
    setArrow(f.arrow, node, e.arrow)
    f.icon:SetPoint("LEFT", indent + ARROW + 1, 0)
    f.icon:SetTexture(node.itemID and C_Item.GetItemIconByID(node.itemID) or 134400) -- 134400: question mark
    f.name:SetWidth(math.max(20, slotW - indent - ARROW - 1 - ICON - 6))
    local name = itemName(node.itemID)
    if node.itemID then
        local need = math.ceil((node.amount or 0) * Reagents.Crafts())
        local have = C_Item.GetItemCount(node.itemID) or 0
        local more = GlobalInventoryAPI and GlobalInventoryAPI.Owned
            and GlobalInventoryAPI.Owned(node.itemID, { excludeOwnBags = true })
        name = (have < need and RED or "|cffffffff") .. have .. "/" .. need .. "|r"
            .. ns.Extra.Suffix(more) .. " " .. name
    end
    if e.extra > 0 then name = GREY .. ("›"):rep(e.extra) .. "|r " .. name end
    if node.crafter and not node.mine then name = name .. " " .. GREY .. node.crafter .. " crafts|r" end
    f.name:SetText(name)
    f.toggle:SetPoint("LEFT", slotW + 2, 0)
    setToggle(f.toggle, node)
    f.price:SetPoint("LEFT", slotW + 2 + TOGGLE + 2, 0)
    f.price:SetWidth(math.max(1, priceW - TOGGLE - 2))
    f.price:SetText(priceText(node))
    f:Show()
    return f
end

local function drawSummary(e, prev, slotW, priceW)
    local f = summaries:Acquire()
    f:SetSize(slotW + 2 + priceW, ROW_H)
    placeBelow(f, prev, 0)
    f.node = e.node
    local indent = INDENT * e.level
    f.arrow:SetPoint("LEFT", indent, 0)
    f.text:SetWidth(math.max(20, slotW - indent - ARROW - 1 - 6))
    f.text:SetText(e.count .. (e.count == 1 and " reagent" or " reagents"))
    f.price:SetPoint("LEFT", slotW + 2 + TOGGLE + 2, 0)
    f.price:SetWidth(math.max(1, priceW - TOGGLE - 2))
    f.price:SetText(money(e.node.cost))
    f:Show()
    return f
end

-- One row of the to-buy list: an item (icon, "name ×amount", cost) or, with no item, a text line.
local function drawBuy(prev, slotW, priceW, item, text)
    local f = buys:Acquire()
    f:SetSize(slotW + 2 + priceW, ROW_H)
    placeBelow(f, prev, 0)
    f.name:ClearAllPoints()
    f.price:ClearAllPoints()
    if item then
        f.icon:SetTexture(C_Item.GetItemIconByID(item.itemID) or 134400)
        f.icon:Show()
        f.name:SetPoint("LEFT", f.icon, "RIGHT", 3, 0)
        f.name:SetWidth(math.max(20, slotW - ICON - 3))
        f.name:SetText(itemName(item.itemID) .. " ×" .. Reagents.Amount(item.amount))
        f.price:SetPoint("LEFT", slotW + 2, 0)
        f.price:SetWidth(math.max(1, priceW))
        f.price:SetText(money(item.cost))
    else
        f.icon:Hide()
        f.name:SetPoint("LEFT", 0, 0)
        f.name:SetWidth(slotW + 2 + priceW)
        f.name:SetText(text)
        f.price:SetText("")
    end
    f:Show()
    return f
end

-- Totals, fixed just above the Create button, lined up with the slots: a small table with
-- a header row, Cost / Value / Profit per crafted item and in total, and what is left to buy.
local TOTAL_ROWS = { "cost", "value", "profit", "toBuy" }
local TOTAL_LABELS = { cost = "Cost", value = "Value", profit = "Profit", toBuy = "To buy" }

local function totalsTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Crafting totals")
    GameTooltip:AddLine("Per item: for one crafted item. A recipe that makes several counts at its average.", 1, 1, 1, true)
    GameTooltip:AddLine("Total: for the crafts in the amount box.", 1, 1, 1, true)
    GameTooltip:AddLine("Value is the auction price after the 5% cut. To buy is the cost left after the reagents in your bags.", 1, 1, 1, true)
    GameTooltip:AddLine("? means an auction price is missing.", 0.5, 0.5, 0.5, true)
    GameTooltip:Show()
end

makeTotals = function(form)
    local f = CreateFrame("Frame", nil, form)
    f:SetHeight(TOTALS_LINE * 5 + 10)
    f:EnableMouse(true)
    f:SetScript("OnEnter", totalsTooltip)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- The tooltip divider along the top: a thin line that fades out at both ends.
    f.divider = f:CreateTexture(nil, "ARTWORK")
    f.divider:SetTexture("Interface\\Common\\UI-TooltipDivider-Transparent")
    f.divider:SetHeight(8)
    f.divider:SetPoint("TOPLEFT", 0, 2)
    f.divider:SetPoint("TOPRIGHT", 0, 2)

    local function cell(font, justify)
        local t = f:CreateFontString(nil, "OVERLAY", font)
        t:SetJustifyH(justify)
        t:SetWordWrap(false)
        t:SetHeight(TOTALS_LINE)
        return t
    end
    f.headEach = cell("GameFontDisableSmall", "RIGHT")
    f.headTotal = cell("GameFontDisableSmall", "RIGHT")
    f.cells = {}
    for i, key in ipairs(TOTAL_ROWS) do
        local y = -(8 + TOTALS_LINE * i)
        local label = cell("GameFontNormalSmall", "LEFT")
        label:SetPoint("TOPLEFT", 0, y)
        label:SetWidth(TOTALS_LABEL_W)
        label:SetText(TOTAL_LABELS[key])
        f.cells[key] = { label = label, each = cell("GameFontHighlightSmall", "RIGHT"), total = cell("GameFontHighlightSmall", "RIGHT"), y = y }
    end
    f.headEach:SetPoint("TOPLEFT", 0, -8)
    f.headTotal:SetPoint("TOPLEFT", 0, -8)
    -- A faint rule between Value and Profit, like a sum line.
    f.rule = f:CreateTexture(nil, "ARTWORK")
    f.rule:SetColorTexture(1, 1, 1, 0.15)
    f.rule:SetHeight(1)
    f.rule:SetPoint("TOPLEFT", TOTALS_LABEL_W, f.cells.profit.y + 1)
    return f
end

local function profitText(v)
    if v == nil then return GREY .. "?|r" end
    if v < 0 then return RED .. "-" .. money(-v) .. "|r" end
    return GREEN .. money(v) .. "|r"
end

local function drawTotals(form, width, plan, c, schematic)
    local n = Reagents.Crafts()
    local price = AuctionValueAPI and schematic.outputItemID
        and AuctionValueAPI.Price(schematic.outputItemID, ns.settings.outputSource)
    local sum = ns.Plan.Summary(plan.cost, price, schematic.quantityMin or 1,
        schematic.quantityMax or schematic.quantityMin or 1, n)
    local toBuy = ns.Plan.ToBuy(c, plan, n)

    -- Two value columns, or one when the total is a single item (it would repeat Per item).
    local both = sum.items ~= 1
    local colW = math.min(TOTALS_COL_W, math.floor((width - TOTALS_LABEL_W) / 2))
    local eachX = TOTALS_LABEL_W
    local totalX = both and (TOTALS_LABEL_W + colW) or TOTALS_LABEL_W
    totals.headEach:SetWidth(colW)
    totals.headEach:SetPoint("TOPLEFT", eachX, -8)
    totals.headEach:SetText("Per item")
    totals.headEach:SetShown(both)
    totals.headTotal:SetWidth(colW)
    totals.headTotal:SetPoint("TOPLEFT", totalX, -8)
    local items = sum.items == math.floor(sum.items) and tostring(sum.items) or ("~" .. math.floor(sum.items + 0.5))
    totals.headTotal:SetText((not both and "Per item") or (n == sum.items and ("Total ×" .. n))
        or ("Total ×" .. n .. " (" .. items .. " items)"))

    for _, key in ipairs(TOTAL_ROWS) do
        local cell = totals.cells[key]
        cell.each:SetWidth(colW)
        cell.each:SetPoint("TOPLEFT", eachX, cell.y)
        cell.total:SetWidth(colW)
        cell.total:SetPoint("TOPLEFT", totalX, cell.y)
        if key == "toBuy" then
            cell.each:SetText("")
            cell.total:SetText(money(toBuy))
        elseif key == "profit" then
            cell.each:SetText(profitText(sum.each.profit))
            cell.total:SetText(profitText(sum.total.profit))
        else
            cell.each:SetText(money(sum.each[key]))
            cell.total:SetText(money(sum.total[key]))
        end
        cell.each:SetShown(both)
    end

    totals.rule:SetWidth(both and colW * 2 or colW)
    totals:SetWidth(width)
    -- x from form.Reagents, y from the Create button: the anchor frame's corner takes one from
    -- each. Camelot puts the Track recipe checkbox in the form's bottom-right corner, in the
    -- row above the Create button, so when it is shown the table sits above it instead.
    local p = page()
    local track = form.TrackRecipeCheckbox
    totalsAnchor:ClearAllPoints()
    totalsAnchor:SetPoint("TOPLEFT", form.Reagents, "TOPLEFT", 1, 0)
    -- QueueUI's row sits in the form's bottom-left; lift the table above it.
    local lift = ns.QueueUI and ns.QueueUI.Height or 0
    if track and track:IsShown() then
        totalsAnchor:SetPoint("BOTTOMRIGHT", track, "TOPRIGHT", 0, 2 + lift)
    elseif p and p.CreateButton then
        totalsAnchor:SetPoint("BOTTOMRIGHT", p.CreateButton, "TOPRIGHT", 0, TOTALS_GAP + lift)
    else
        totalsAnchor:SetPoint("BOTTOMRIGHT", form, "BOTTOMRIGHT", 0, 40 + lift)
    end
    totals:SetPoint("BOTTOMLEFT", totalsAnchor, "BOTTOMLEFT", 0, 0)
    totals:Show()
end

-- Layout --------------------------------------------------------------------------------

local anchored = false -- true while Blizzard's basic slots are in our column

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

-- Our frames hidden and Blizzard's layout back.
local function restore(form)
    releaseFrames()
    if foldToggle then foldToggle:Hide() end
    if pane then pane:Release() end
    regrid(form)
end

-- Whether the form shows a recipe of this character's own that can be queued: not a
-- recraft, salvage, linked/guild/NPC list or the minimized window. Ignores the price option.
function Reagents.CanQueue(form)
    local info = form.currentRecipeInfo
    local schematic = form.recipeSchematic
    if not (ns.settings and ns.recipes and info and schematic) then return false end
    if form.isRecraft or info.isRecraft then return false end
    if schematic.recipeType == Enum.TradeskillRecipeType.Salvage then return false end
    if not (Professions.InLocalCraftingMode and Professions.InLocalCraftingMode()) then return false end
    if ProfessionsUtil and ProfessionsUtil.IsCraftingMinimized and ProfessionsUtil.IsCraftingMinimized() then
        return false
    end
    return true
end

function Reagents.ShouldDraw(form)
    if not (ns.settings and ns.settings.prices and Reagents.CanQueue(form)) then return false end
    return #basicSlots(form) > 0 and form.Reagents ~= nil
end

-- Width from the slots' left edge to just inside the form's right edge.
local function columnWidth(form)
    local right, left = form:GetRight(), form.Reagents:GetLeft()
    if not (right and left) then return COLUMN_W end
    return math.floor(right - RIGHT_PAD - (left + 1))
end

-- "Unfold all" / "Fold all" after the "Reagents:" label; hidden when nothing is crafted.
local function drawFoldToggle(form, plan)
    local state = ns.Tree.FoldState(plan, isOpen)
    local label = form.Reagents.Label
    if not (state and label) then
        foldToggle:Hide()
        return
    end
    foldToggle.text:SetText(state == "unfold" and "Unfold all" or "Fold all")
    foldToggle:SetWidth(foldToggle.text:GetStringWidth() + 4)
    foldToggle:ClearAllPoints()
    foldToggle:SetPoint("LEFT", label, "LEFT", label:GetStringWidth() + 6, 0)
    foldToggle:SetFrameLevel(form.Reagents:GetFrameLevel() + 2)
    foldToggle:Show()
end

-- The column in the pane, top to bottom: the tree's entries, then the optional and finishing
-- containers. Returns the content's height.
local function drawColumn(form, entries, slotW, priceW, toBuy)
    local prev, height = nil, 0
    for _, e in ipairs(entries) do
        if e.kind == "slot" then
            local slot = e.slot
            pane:Adopt(slot)
            local gap = prev and SLOT_GAP or 0
            placeBelow(slot, prev, gap)
            height = height + gap + slot:GetHeight()
            prev = slot
            if e.node then
                drawOverlay(slot, e.node, priceW, e.arrow)
                hookSlot(slot, e.node)
            end
        elseif e.kind == "row" then
            prev = drawRow(e, prev, slotW, priceW)
            height = height + ROW_H
        else
            prev = drawSummary(e, prev, slotW, priceW)
            height = height + ROW_H
        end
    end
    if toBuy then
        prev = drawBuy(prev, slotW, priceW, nil, GOLD .. "To buy|r")
        height = height + ROW_H
        for _, item in ipairs(toBuy) do
            prev = drawBuy(prev, slotW, priceW, item)
            height = height + ROW_H
        end
        if #toBuy == 0 then
            prev = drawBuy(prev, slotW, priceW, nil, GREY .. "Nothing to buy|r")
            height = height + ROW_H
        end
    end
    anchored = true
    -- Blizzard sizes Reagents to its slots; with them moved out it must measure again.
    if form.Reagents.Layout then form.Reagents:Layout() end

    -- Optional reagents under the last entry; finishing reagents keep Blizzard's anchor beside
    -- them (or take their place when there are none).
    local opt, fin = form.OptionalReagents, form.FinishingReagents
    local bottom = height
    if opt then
        pane:Adopt(opt)
        opt:ClearAllPoints()
        opt:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -OPTIONAL_GAP)
        if opt:IsShown() then bottom = height + OPTIONAL_GAP + opt:GetHeight() end
    end
    if fin then
        pane:Adopt(fin)
        if fin:IsShown() then
            if not (opt and opt:IsShown()) then
                fin:ClearAllPoints()
                fin:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -OPTIONAL_GAP)
            end
            bottom = math.max(bottom, height + OPTIONAL_GAP + fin:GetHeight())
        end
    end
    return bottom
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

    local slots = {}
    for _, slot in ipairs(basicSlots(form)) do
        local rss = slot:GetReagentSlotSchematic()
        slots[#slots + 1] = { slot = slot, node = rss and bySlot[rss.slotIndex] }
    end
    local list = ns.settings.display == "list"
    local entries = ns.Tree.Entries(slots, rest, isOpen)
    if list then
        local only = {}
        for _, e in ipairs(entries) do
            if e.kind == "slot" then
                e.arrow = nil
                only[#only + 1] = e
            end
        end
        entries = only
    end

    local slotW = slots[1].slot:GetWidth()
    local colW = columnWidth(form)
    local priceW = colW - slotW - 2
    drawTotals(form, colW, plan, c, schematic)
    if list then foldToggle:Hide() else drawFoldToggle(form, plan) end
    pane:Begin(currentRecipeID, colW, totals)
    local toBuy = list and ns.Plan.ToBuyList(c, plan, Reagents.Crafts()) or nil
    pane:Finish(drawColumn(form, entries, slotW, priceW, toBuy))
end

local function redraw(form)
    local schematic = Reagents.ShouldDraw(form) and C_TradeSkillUI.GetRecipeSchematic(form.currentRecipeInfo.recipeID, false)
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
        if ns.QueueUI then ns.QueueUI.Update() end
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
