-- Nav: clicking a crafted reagent opens its recipe (switching profession if needed) with the
-- craft amount set, and a breadcrumb bar at the top of the schematic form leads back.
-- Everything touching the client degrades to doing nothing when a frame or API is missing.
local _, ns = ...

local Nav = {}
ns.Nav = Nav

local BAR_H, PENDING_TIMEOUT = 16, 2
local GREY, GOLD = "|cff808080", "|cffffd100"

-- Pure trail helpers (tested offline) -----------------------------------------------------
-- A trail is a list of crumbs { recipeID, crafts, name }.

-- Appends `crumb`; when the last crumb is the same recipe it is updated in place instead.
function Nav.Push(trail, crumb)
    local last = trail[#trail]
    if last and last.recipeID == crumb.recipeID then
        last.crafts = crumb.crafts
        last.name = crumb.name or last.name
    else
        trail[#trail + 1] = crumb
    end
end

-- Keeps the first `n` crumbs.
function Nav.Truncate(trail, n)
    for i = #trail, n + 1, -1 do trail[i] = nil end
end

function Nav.IndexOf(trail, recipeID)
    for i, crumb in ipairs(trail) do
        if crumb.recipeID == recipeID then return i end
    end
end

-- Client side ------------------------------------------------------------------------------

local trail = {}
local pending -- { recipeID, crafts }: set on a click, cleared once the box has been set

local function page()
    return ProfessionsFrame and ProfessionsFrame.CraftingPage
end

local function nameOf(recipeID, output)
    local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
    local name = info and info.name
    if not name and output then name = C_Item.GetItemNameByID(output) end
    return name or "?"
end

local bar, buttons, seps

local function ensureBar(form)
    if bar then return end
    bar = CreateFrame("Frame", nil, form)
    bar:SetHeight(BAR_H)
    bar:SetPoint("TOPLEFT", form, "TOPLEFT", 6, -2)
    bar:SetPoint("TOPRIGHT", form, "TOPRIGHT", -6, -2)
    bar:SetFrameLevel(form:GetFrameLevel() + 10)
    buttons, seps = {}, {}
end

-- Makes the trail agree with the displayed recipe: cut to it if it is on the trail, else
-- clear. Nothing displayed (window closed) clears it.
local redrawBar -- defined below

local function reconcile()
    local p = page()
    local form = p and p.SchematicForm
    local info = form and form:IsVisible() and form.currentRecipeInfo
    local i = info and Nav.IndexOf(trail, info.recipeID)
    Nav.Truncate(trail, i or 0)
    redrawBar()
end

local function open(recipeID, crafts)
    if not (C_TradeSkillUI and C_TradeSkillUI.OpenRecipe) then return end
    pending = { recipeID = recipeID, crafts = crafts }
    local mine = pending
    C_Timer.After(PENDING_TIMEOUT, function()
        if pending == mine then
            pending = nil
            reconcile()
        end
    end)
    C_TradeSkillUI.OpenRecipe(recipeID)
end

local function crumbClicked(self)
    local crumb = trail[self.index]
    if not crumb then return end
    Nav.Truncate(trail, self.index)
    open(crumb.recipeID, crumb.crafts)
    ns.Refresh()
end

local function getButton(i)
    local b = buttons[i]
    if b then return b end
    b = CreateFrame("Button", nil, bar)
    b:SetHeight(BAR_H)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT")
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnClick", crumbClicked)
    b.index = i
    buttons[i] = b
    return b
end

local function getSep(i)
    local s = seps[i]
    if not s then
        s = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        s:SetText(" › ")
        seps[i] = s
    end
    return s
end

function redrawBar()
    local p = page()
    local form = p and p.SchematicForm
    if not form then return end
    ensureBar(form)
    for _, b in ipairs(buttons) do b:Hide() end
    for _, s in ipairs(seps) do s:Hide() end
    if #trail < 2 then
        bar:Hide()
        return
    end
    local x = 0
    for i, crumb in ipairs(trail) do
        if i > 1 then
            local s = getSep(i)
            s:ClearAllPoints()
            s:SetPoint("LEFT", bar, "LEFT", x, 0)
            s:Show()
            x = x + s:GetStringWidth()
        end
        local b = getButton(i)
        local last = i == #trail
        b.text:SetText((last and GOLD or "") .. crumb.name .. " ×" .. crumb.crafts .. (last and "|r" or ""))
        b:SetWidth(b.text:GetStringWidth())
        b:ClearAllPoints()
        b:SetPoint("LEFT", bar, "LEFT", x, 0)
        b:Show()
        x = x + b:GetWidth()
    end
    bar:Show()
end

-- Click-through: the clicked node is a crafted reagent of the open recipe.
Nav.reagentClicked = function(node, topRecipeID, crafts)
    if not (node and node.recipe and node.mine and topRecipeID) then return end
    local needed = math.ceil(node.amount * crafts)
    local target = ns.Plan.CraftsNeeded(needed, C_Item.GetItemCount(node.itemID), node.recipe.qmin or 1)
    local info = C_TradeSkillUI.GetRecipeInfo(topRecipeID)
    Nav.Push(trail, { recipeID = topRecipeID, crafts = crafts, name = nameOf(topRecipeID, info and info.outputItemID) })
    Nav.Push(trail, { recipeID = node.recipe.recipeID, crafts = target, name = nameOf(node.recipe.recipeID, node.recipe.output) })
    open(node.recipe.recipeID, target)
    ns.Refresh()
end

local function setAmount(p, form)
    local info = form.currentRecipeInfo
    if not (pending and info and info.recipeID == pending.recipeID) then return end
    local box = p.CreateMultipleInputBox
    local crafts = pending.crafts
    pending = nil
    -- Blizzard disables the box when nothing is craftable; leave it alone then.
    if box and not (box.IsEnabled and not box:IsEnabled()) then box:SetValue(crafts) end
end

local installed
local function install()
    local p = page()
    local form = p and p.SchematicForm
    if installed or not form then return end
    installed = true
    -- Blizzard sets the box in ValidateControls after SelectRecipe; ours runs after that.
    hooksecurefunc(p, "ValidateControls", function(self) setAmount(self, form) end)
    hooksecurefunc(form, "Init", function(self)
        local info = self.currentRecipeInfo
        if info and not pending then
            -- Picked from the list: a recipe on the trail cuts it there, any other ends it.
            reconcile()
            return
        end
        redrawBar()
    end)
    ns.OnRefresh(redrawBar)
end

ns.OnLoaded(function()
    ns.Reagents.OnRowClick(Nav.reagentClicked)
    if C_AddOns.IsAddOnLoaded("Blizzard_Professions") then install() end
end)

ns.On("ADDON_LOADED", function(name)
    if name == "Blizzard_Professions" and ns.settings then install() end
end)

ns.On("TRADE_SKILL_CLOSE", function()
    -- Switching profession may close and reopen the window; keep the trail then.
    if pending then return end
    Nav.Truncate(trail, 0)
    if bar then bar:Hide() end
end)
