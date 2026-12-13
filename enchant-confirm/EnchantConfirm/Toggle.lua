-- The tick left of the profession window's Enchant button (CraftingPage.CreateButton),
-- shown only on recipes that enchant an item. When "Enchant All" (CreateAllButton) is
-- shown, the tick moves left of it so the two don't overlap. Ticked means enchants are
-- replaced without the game asking.
local _, ns = ...

local PROFESSIONS = "Blizzard_Professions"
local tick

local function isEnchantRecipe(page)
    local form = page.SchematicForm
    local ok, yes = pcall(function()
        return form:GetTransaction():IsRecipeType(Enum.TradeskillRecipeType.Enchant)
    end)
    return ok and yes
end

local function update()
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    if not (tick and page) then return end
    local show = page:IsShown() and page.CreateButton:IsShown() and isEnchantRecipe(page)
    tick:SetShown(show)
    if not show then return end
    tick:SetChecked(ns.settings.skip)
    local left = page.CreateAllButton:IsShown() and page.CreateAllButton or page.CreateButton
    tick:ClearAllPoints()
    tick:SetPoint("RIGHT", left, "LEFT", -4, 0)
end

local function install()
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    if tick or not (page and page.CreateButton and page.CreateAllButton and page.SchematicForm) then return end
    tick = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    tick:SetSize(24, 24)
    tick:SetFrameLevel(page.CreateButton:GetFrameLevel())
    local label = tick:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    label:SetPoint("RIGHT", tick, "LEFT", -1, 0)
    label:SetText("Skip confirm?")
    if tick.Text then tick.Text:SetText("") end
    tick:SetHitRectInsets(-((tonumber(label:GetStringWidth()) or 0) + 2), 0, 0, 0) -- the label is clickable too
    tick:SetScript("OnClick", function(self)
        ns.SetSkip(self:GetChecked())
    end)
    tick:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Skip confirm?")
        GameTooltip:AddLine("Ticked: an item's enchant is replaced without asking. "
            .. "Unticked: the game asks first, as usual.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    tick:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Blizzard calls page:ValidateControls() whenever the buttons change; the
    -- TransactionUpdated callback holds the original function, so follow that event too.
    hooksecurefunc(page, "ValidateControls", update)
    EventRegistry:RegisterCallback("Professions.TransactionUpdated", update, tick)
    for _, button in ipairs({ page.CreateButton, page.CreateAllButton }) do
        button:HookScript("OnShow", update)
        button:HookScript("OnHide", update)
    end
    ns.changed[#ns.changed + 1] = update
    update()
end

ns.OnLoaded(function()
    if C_AddOns.IsAddOnLoaded(PROFESSIONS) then install() end
end)

ns.On("ADDON_LOADED", function(name)
    if name == PROFESSIONS and ns.settings then install() end
end)
