-- Professions: adds "(+x)" to the profession window. A reagent row shows how many more of the
-- reagent the group owns outside this character's bags; a recipe row shows how many more crafts
-- the group's stock allows. Hooks only (hooksecurefunc); text is always rebuilt from a base value.
local _, ns = ...
local Professions = {}
ns.Professions = Professions

local TEMPLATES = "Blizzard_ProfessionsTemplates"

function Professions.Suffix(x)
    if not x or x <= 0 then return "" end
    return " |cff7fd47f(+" .. x .. ")|r"
end

-- Inserts the suffix right after a leading have/need count ("2/6 Linen" -> "2/6 (+15) Linen").
function Professions.WithReagentSuffix(baseText, x)
    local suffix = Professions.Suffix(x)
    if suffix == "" then return baseText end
    local count = baseText:match("^%d+/%d+")
    if not count then return baseText .. suffix end
    return count .. suffix .. baseText:sub(#count + 1)
end

-- Everything below needs the client. ----------------------------------------------------

local slotCache = {}

local function slotsFor(recipeID)
    local slots = slotCache[recipeID]
    if not slots then
        slots = ns.Craft.Slots(C_TradeSkillUI.GetRecipeSchematic(recipeID, false))
        slotCache[recipeID] = slots
    end
    return slots
end

local function reagentExtra(slotSchematic)
    if not (ns.settings.reagentExtra and slotSchematic and slotSchematic.required) then return 0 end
    local ids = {}
    for _, reagent in ipairs(slotSchematic.reagents) do
        if reagent.itemID then ids[#ids + 1] = reagent.itemID end
    end
    return ns.Craft.ReagentExtra(ns.store, ns.group, ns.guid, ids)
end

-- Blizzard's Update() sets the colored nameText after SetNameText, so we re-set it from the base.
-- The suffix's own |r would end the color early, so the color is re-opened after it.
local function decorateSlot(slot)
    local base = slot.giBase
    if not base or not slot.Name:IsShown() then return end
    local color = slot:GetNameColor()
    local open = color:GenerateHexColorMarkup()
    local text = Professions.WithReagentSuffix(base, reagentExtra(slot:GetReagentSlotSchematic()))
    slot.Name:SetText(color:WrapTextInColorCode((text:gsub("|r", "|r" .. open))))
end

local function decorateRecipe(row, node, hideCraftableCount)
    if hideCraftableCount then return end
    local info = node:GetData().recipeInfo
    info = _G.Professions.GetHighestLearnedRecipe(info) or info
    local native = C_TradeSkillUI.GetCraftableCount(info.recipeID)
    local x = 0
    if ns.settings.recipeExtra then
        x = ns.Craft.RecipeExtra(ns.store, ns.group, slotsFor(info.recipeID), native)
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

local pending

local function refresh()
    pending = false
    if not (ProfessionsFrame and ProfessionsFrame:IsShown()) then return end
    local page = ProfessionsFrame.CraftingPage
    if not page then return end
    page.RecipeList.ScrollBox:ForEachFrame(function(row)
        if row.Count and row.giNode then decorateRecipe(row, row.giNode, row.giHide) end
    end)
    for _, slot in ipairs(page.SchematicForm:GetSlots()) do
        if not slot.continuableContainer:AreAnyLoadsOutstanding() then decorateSlot(slot) end
    end
end

local installed

-- Redraw soon; calls within 0.2 s share one redraw. Does nothing until the hooks are installed.
function Professions.Refresh()
    if not installed or pending then return end
    pending = true
    C_Timer.After(0.2, refresh)
end

local function install()
    if installed then return end
    installed = true

    hooksecurefunc(ProfessionsRecipeListRecipeMixin, "Init", function(self, node, hideCraftableCount)
        self.giNode, self.giHide = node, hideCraftableCount
        decorateRecipe(self, node, hideCraftableCount)
    end)
    hooksecurefunc(ProfessionsReagentSlotMixin, "SetNameText", function(self, text)
        self.giBase = text
    end)
    hooksecurefunc(ProfessionsReagentSlotMixin, "Update", function(self)
        -- Update() bails out while item loads are outstanding; leave its state alone then.
        if self.continuableContainer:AreAnyLoadsOutstanding() then return end
        decorateSlot(self)
    end)

    ns.store:OnChange(Professions.Refresh)
end

ns.OnLoaded(function()
    if C_AddOns.IsAddOnLoaded(TEMPLATES) then install() end
end)

ns.On("ADDON_LOADED", function(name)
    if name == TEMPLATES and ns.store then install() end
end)
