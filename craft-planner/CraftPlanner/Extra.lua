-- Extra: the "(+x)" math for the profession window. Pure Lua: touches no WoW globals.
-- `owned(itemID)` is a callback giving the count the caller wants included.
local _, ns = ...

local Extra = {}
ns.Extra = Extra

function Extra.Suffix(x)
    if not x or x <= 0 then return "" end
    return " |cff7fd47f(+" .. x .. ")|r"
end

-- Inserts the suffix right after a leading have/need count ("2/6 Linen" -> "2/6 (+15) Linen").
function Extra.WithReagentSuffix(baseText, x)
    local suffix = Extra.Suffix(x)
    if suffix == "" then return baseText end
    local count = baseText:match("^%d+/%d+")
    if not count then return baseText .. suffix end
    return count .. suffix .. baseText:sub(#count + 1)
end

-- Reagent row (+x): owned copies of itemIDs.
function Extra.ReagentExtra(owned, itemIDs)
    local total = 0
    for _, id in ipairs(itemIDs) do total = total + owned(id) end
    return total
end

-- Recipe (+x): crafts the owned stock allows beyond the `native` count, limited by the scarcest slot.
function Extra.RecipeExtra(owned, slots, native)
    if #slots == 0 then return 0 end
    local craftable = math.huge
    for _, slot in ipairs(slots) do
        local total = 0
        for _, id in ipairs(slot.itemIDs) do total = total + owned(id) end
        craftable = math.min(craftable, math.floor(total / slot.qty))
    end
    return math.max(0, craftable - native)
end

-- Everything below needs the client. ----------------------------------------------------

local TEMPLATES = "Blizzard_ProfessionsTemplates"

local slotCache = {}

local function slotsFor(recipeID)
    local slots = slotCache[recipeID]
    if not slots then
        slots = ns.RecipeSlots(C_TradeSkillUI.GetRecipeSchematic(recipeID, false))
        slotCache[recipeID] = slots
    end
    return slots
end

local function ownedOutsideBags(itemID)
    return GlobalInventoryAPI.Owned(itemID, { excludeOwnBags = true })
end

local function ownedTotal(itemID)
    return GlobalInventoryAPI.Owned(itemID)
end

local function reagentExtra(slotSchematic)
    if not (GlobalInventoryAPI and ns.settings.reagentExtra and slotSchematic and slotSchematic.required) then
        return 0
    end
    local ids = {}
    for _, reagent in ipairs(slotSchematic.reagents) do
        if reagent.itemID then ids[#ids + 1] = reagent.itemID end
    end
    return Extra.ReagentExtra(ownedOutsideBags, ids)
end

-- Blizzard's Update() sets the colored nameText after SetNameText, so we re-set it from the base.
-- The suffix's own |r would end the color early, so the color is re-opened after it.
local function decorateSlot(slot)
    local base = slot.cpBase
    if not base or not slot.Name:IsShown() then return end
    local color = slot:GetNameColor()
    local open = color:GenerateHexColorMarkup()
    local text = Extra.WithReagentSuffix(base, reagentExtra(slot:GetReagentSlotSchematic()))
    slot.Name:SetText(color:WrapTextInColorCode((text:gsub("|r", "|r" .. open))))
end

local function decorateRecipe(row, node, hideCraftableCount)
    if hideCraftableCount then return end
    local info = node:GetData().recipeInfo
    info = _G.Professions.GetHighestLearnedRecipe(info) or info
    local native = C_TradeSkillUI.GetCraftableCount(info.recipeID)
    local x = 0
    if GlobalInventoryAPI and ns.settings.recipeExtra then
        x = Extra.RecipeExtra(ownedTotal, slotsFor(info.recipeID), native)
    end
    local nativeText = native > 0 and (" [" .. native .. "]") or ""
    if x > 0 then
        row.Count:SetText(nativeText .. " (+" .. x .. ") ")
        row.Count:Show()
    elseif native > 0 then
        row.Count:SetText(nativeText .. " ")
        row.Count:Show()
    else
        row.Count:Hide()
    end
    -- Same label sizing as ProfessionsRecipeListRecipeMixin:Init.
    local rightFramesWidth = 0
    if row.LockedIcon:IsShown() then rightFramesWidth = row.LockedIcon:GetWidth() end
    local countWidth = row.Count:IsShown() and row.Count:GetStringWidth() or 0
    local width = row:GetWidth() - (rightFramesWidth + countWidth + 10 + row.SkillUps:GetWidth())
    row.Label:SetWidth(row:GetWidth())
    row.Label:SetWidth(math.min(width, row.Label:GetStringWidth()))
end

local function redraw()
    if not (GlobalInventoryAPI and ProfessionsFrame and ProfessionsFrame:IsShown()) then return end
    local page = ProfessionsFrame.CraftingPage
    if not page then return end
    page.RecipeList.ScrollBox:ForEachFrame(function(row)
        if row.Count and row.cpNode then decorateRecipe(row, row.cpNode, row.cpHide) end
    end)
    for _, slot in ipairs(page.SchematicForm:GetSlots()) do
        if not slot.continuableContainer:AreAnyLoadsOutstanding() then decorateSlot(slot) end
    end
end

local installed

local function install()
    if installed then return end
    installed = true

    hooksecurefunc(ProfessionsRecipeListRecipeMixin, "Init", function(self, node, hideCraftableCount)
        self.cpNode, self.cpHide = node, hideCraftableCount
        if GlobalInventoryAPI then decorateRecipe(self, node, hideCraftableCount) end
    end)
    hooksecurefunc(ProfessionsReagentSlotMixin, "SetNameText", function(self, text)
        self.cpBase = text
    end)
    hooksecurefunc(ProfessionsReagentSlotMixin, "Update", function(self)
        if not GlobalInventoryAPI then return end
        -- Update() bails out while item loads are outstanding; leave its state alone then.
        if self.continuableContainer:AreAnyLoadsOutstanding() then return end
        decorateSlot(self)
    end)
end

ns.OnRefresh(redraw)

ns.OnLoaded(function()
    if GlobalInventoryAPI then GlobalInventoryAPI.OnChange(ns.Refresh) end
    if C_AddOns.IsAddOnLoaded(TEMPLATES) then install() end
end)

ns.On("ADDON_LOADED", function(name)
    if name == TEMPLATES and ns.settings then install() end
end)
