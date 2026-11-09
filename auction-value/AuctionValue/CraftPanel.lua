-- Crafting cost panel beside the profession window: per-reagent prices, the total, the cost of
-- what is missing, the product's value after the AH cut and the profit. The numbers come from
-- Price.Recipe; this file only gathers the inputs and draws them. Hooks only (hooksecurefunc).
local _, ns = ...
local CraftPanel = {}
ns.CraftPanel = CraftPanel

local PROFESSIONS = "Blizzard_Professions"
local ROW_H, PAD, HEADER_H = 18, 10, 20
local W_NAME, W_HAVE, W_UNIT, W_COST = 130, 46, 100, 100
local WIDTH = PAD * 2 + 18 + W_NAME + W_HAVE + W_UNIT + W_COST

local SOURCE_NAMES = {
    curLow = "current lowest",
    curMed = "current median",
    weekLow = "7-day lowest",
    weekMed = "7-day median",
}

local GREY, RED, GREEN = "|cff9d9d9d", "|cffff4040", "|cff40ff40"

-- Same selection as GlobalInventory's Craft.Slots: required, non-zero reagent slots.
local function slotsOf(schematic)
    local slots = {}
    for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
        if slot.required and slot.quantityRequired > 0 then
            local itemIDs = {}
            for _, reagent in ipairs(slot.reagents) do
                if reagent.itemID then itemIDs[#itemIDs + 1] = reagent.itemID end
            end
            if #itemIDs > 0 then slots[#slots + 1] = { itemIDs = itemIDs, qty = slot.quantityRequired } end
        end
    end
    return slots
end

local function money(copper)
    return GetMoneyString(math.floor(copper + 0.5), true)
end

local function moneyOrUnknown(copper)
    if not copper then return GREY .. "?|r" end
    return money(copper)
end

-- Everything below needs the client. ----------------------------------------------------

local panel, recipeID
local rows, footer = {}, {}
local pending

local function newRow()
    local row = CreateFrame("Frame", nil, panel)
    row:SetSize(WIDTH - PAD * 2, ROW_H)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT")
    local function text(width, justify, anchorTo, x)
        local fs = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        fs:SetWidth(width)
        fs:SetJustifyH(justify)
        fs:SetWordWrap(false)
        fs:SetPoint("LEFT", anchorTo, "RIGHT", x, 0)
        return fs
    end
    row.name = text(W_NAME, "LEFT", row.icon, 2)
    row.have = text(W_HAVE, "RIGHT", row.name, 0)
    row.unit = text(W_UNIT, "RIGHT", row.have, 0)
    row.cost = text(W_COST, "RIGHT", row.unit, 0)
    return row
end

local function newFooterLine()
    local line = CreateFrame("Frame", nil, panel)
    line:SetSize(WIDTH - PAD * 2, ROW_H)
    line.label = line:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    line.label:SetPoint("LEFT")
    line.value = line:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    line.value:SetPoint("RIGHT")
    return line
end

local function itemName(id)
    return C_Item.GetItemNameByID(id) or ("item:" .. id)
end

local function build()
    panel = CreateFrame("Frame", "AuctionValueCraftPanel", ProfessionsFrame.CraftingPage.SchematicForm,
        "TooltipBackdropTemplate")
    panel:SetWidth(WIDTH)
    panel:SetFrameStrata("HIGH")
    panel:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", 4, 0)
    panel:Hide()
    panel.header = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    panel.header:SetPoint("TOPLEFT", PAD, -PAD)
    panel.note = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    for i = 1, 4 do footer[i] = newFooterLine() end
    footer[1].label:SetText("Total")
    footer[2].label:SetText("To buy")
    footer[3].label:SetText("Value (after cut)")
    footer[4].label:SetText("Profit")
end

local function hide()
    if panel then panel:Hide() end
end

local function update()
    pending = false
    if not panel then return end
    if not (ns.settings and ns.settings.craftPanel and ns.db and recipeID) then return hide() end
    local group = ns.Group()
    if not group then return hide() end
    local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
    local slots = schematic and slotsOf(schematic)
    if not slots or #slots == 0 then return hide() end
    local output
    if schematic.outputItemID then
        output = { schematic.outputItemID, schematic.quantityMin or 1, schematic.quantityMax or schematic.quantityMin or 1 }
    end
    local source = ns.settings.craftSource
    local result = ns.Price.Recipe(ns.db, group, slots, output,
        function(id) return C_Item.GetItemCount(id, true) end, source, time())

    panel.header:SetText("Crafting cost  " .. GREY .. "(" .. (SOURCE_NAMES[source] or tostring(source)) .. ")|r")

    local y = -(PAD + HEADER_H)
    for i, data in ipairs(result.rows) do
        local row = rows[i]
        if not row then
            row = newRow()
            rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, y)
        y = y - ROW_H
        row.icon:SetTexture(C_Item.GetItemIconByID(data.itemID))
        row.name:SetText(itemName(data.itemID))
        local color = data.have < data.qty and RED or ""
        row.have:SetText(color .. data.have .. "/" .. data.qty .. (color ~= "" and "|r" or ""))
        row.unit:SetText(moneyOrUnknown(data.unit))
        row.cost:SetText(moneyOrUnknown(data.cost))
        row:Show()
    end
    for i = #result.rows + 1, #rows do rows[i]:Hide() end

    y = y - 4
    local profitText
    if result.profit then
        local color = result.profit >= 0 and GREEN or RED
        local sign = result.profit < 0 and "-" or ""
        profitText = color .. sign .. money(math.abs(result.profit)) .. "|r"
    else
        profitText = GREY .. "?|r"
    end
    local values = {
        moneyOrUnknown(result.total),
        moneyOrUnknown(result.toBuy),
        moneyOrUnknown(result.value),
        profitText,
    }
    for i, line in ipairs(footer) do
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, y)
        line.value:SetText(values[i])
        line:Show()
        y = y - ROW_H
    end
    if result.complete then
        panel.note:Hide()
    else
        panel.note:ClearAllPoints()
        panel.note:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, y)
        panel.note:SetText(GREY .. "Some prices unknown|r")
        panel.note:Show()
        y = y - ROW_H
    end
    panel:SetHeight(-y + PAD)
    panel:Show()
end

-- Redraw soon; calls within 0.2 s share one redraw.
local function schedule()
    if pending then return end
    pending = true
    C_Timer.After(0.2, update)
end

-- For the options window: redraws at once with the current settings.
function CraftPanel.Refresh()
    if not panel then return end
    update()
end

local installed

local function install()
    if installed or not (ProfessionsFrame and ProfessionsFrame.CraftingPage) then return end
    installed = true
    build()
    local form = ProfessionsFrame.CraftingPage.SchematicForm
    -- Init receives the recipe actually shown (the highest learned rank).
    hooksecurefunc(form, "Init", function(_, recipeInfo)
        recipeID = recipeInfo and recipeInfo.recipeID
        update()
    end)
    form:HookScript("OnHide", hide)
    ns.On("BAG_UPDATE_DELAYED", function()
        if panel:IsShown() then schedule() end
    end)
    ns.On("GET_ITEM_INFO_RECEIVED", function()
        if panel:IsShown() then schedule() end
    end)
    -- The form may already show a recipe when we load.
    local info = form.GetRecipeInfo and form:GetRecipeInfo()
    if info then
        recipeID = info.recipeID
        schedule()
    end
end

ns.OnLoaded(function()
    C_Timer.After(0, function()
        if C_AddOns.IsAddOnLoaded(PROFESSIONS) then install() end
    end)
end)

ns.On("ADDON_LOADED", function(name)
    if name == PROFESSIONS and ns.settings then C_Timer.After(0, install) end
end)
