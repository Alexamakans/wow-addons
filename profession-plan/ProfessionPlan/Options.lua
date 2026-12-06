-- Options window: Esc > Options > AddOns > ProfessionPlan.
local _, ns = ...

ns.SOURCES = {
    { "curLow", "Current low" },
    { "curMed", "Current median" },
    { "curHigh", "Current high" },
    { "weekLow", "7-day low" },
    { "weekMed", "7-day median" },
    { "weekHigh", "7-day high" },
}

ns.REAGENT_SOURCES = { { "listings", "Buying now (the listings)" } }
for _, s in ipairs(ns.SOURCES) do ns.REAGENT_SOURCES[#ns.REAGENT_SOURCES + 1] = s end

ns.FLOOD_WARN = { { 0, "Off" }, { 10, "10%" }, { 25, "25%" }, { 50, "50%" }, { 100, "100%" } }

ns.SELL_CHOICES = {
    { "best", "Best of AH and vendor" },
    { "ah", "On the auction house" },
    { "vendor", "To a vendor" },
    { "none", "Not counted" },
}

-- Which recipes leveling routes may use, besides known ones.
ns.RECIPES_TIP = "Leveling routes always use the recipes this character knows. Trainer recipes adds those a trainer teaches (with the training cost); Recipe items adds those taught by a recipe item (a pattern, plans, ...) a vendor or the auction house has been seen selling, with its price."

-- The recipes dropdown's text for the current choice.
function ns.RecipesLabel()
    local s = ns.settings
    if s.useTrainer and s.useItems then return "Known + trainer + recipe items" end
    if s.useTrainer then return "Known + trainer" end
    if s.useItems then return "Known + recipe items" end
    return "Known recipes only"
end

ns.PER_CRAFT_MAX = 100000 -- 10g

local function perCraftLabel(v)
    return v == 0 and "Off" or GetMoneyString(v, true)
end

-- Typing the fewer-crafts amount, besides dragging its slider.
local perCraftSetting
local function setPerCraft(box)
    local copper = ns.Money.Parse(box:GetText())
    if copper and perCraftSetting then
        perCraftSetting:SetValue(math.max(0, math.min(copper, ns.PER_CRAFT_MAX)))
    end
end

local function registerPerCraftPopup()
    StaticPopupDialogs["PROFESSIONPLAN_PERCRAFT"] = {
        text = "Count each craft as costing (for example 1g 50s, 75s or 20c; a number alone is silver; up to 10g):",
        button1 = ACCEPT,
        button2 = CANCEL,
        hasEditBox = 1,
        maxLetters = 16,
        OnShow = function(dialog)
            local box = dialog.GetEditBox and dialog:GetEditBox() or dialog.editBox
            box:SetText(ns.Money.Text(ns.settings.perCraft))
            box:HighlightText()
        end,
        OnAccept = function(dialog) setPerCraft(dialog.GetEditBox and dialog:GetEditBox() or dialog.editBox) end,
        EditBoxOnEnterPressed = function(box)
            setPerCraft(box)
            box:GetParent():Hide()
        end,
        EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
end

-- Copper values for the minimum profit.
ns.MIN_PROFITS = {
    { 0, "None" }, { 1000, "10s" }, { 2500, "25s" }, { 5000, "50s" }, { 10000, "1g" },
    { 25000, "2g 50s" }, { 50000, "5g" }, { 100000, "10g" },
}

local function refresh() if ns.Window then ns.Window:QueueRefresh() end end

-- Excluded recipes, all or (skillLine) one profession's.
function ns.ExcludedFor(skillLine)
    local list = {}
    for id in pairs(ns.data.excluded) do
        local r = ns.Data.Get(id)
        if r and (not skillLine or r.p == skillLine) then list[#list + 1] = r end
    end
    return list
end

-- The excluded recipes as ticked checkboxes, A-Z: untick one to let routes use it again.
-- The list is taken when the menu opens, so an unticked one stays until it closes. The
-- window's Excluded button (owner) lists only its profession's (skillLine); Options lists
-- all, with their profession. Clear all clears only what is listed.
function ns.PickExcluded(owner, skillLine)
    local list = {}
    for _, r in ipairs(ns.ExcludedFor(skillLine)) do
        local label = skillLine and r.n or ("%s (%s)"):format(r.n, ns.ProfessionName(r.p) or "?")
        list[#list + 1] = { recipe = r, label = label }
    end
    table.sort(list, function(a, b) return a.label:lower() < b.label:lower() end)
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("Excluded from routes")
        for _, e in ipairs(list) do
            root:CreateCheckbox(e.label, function() return ns.Knowledge.Excluded(e.recipe) end, function()
                ns.Knowledge.SetExcluded(e.recipe, not ns.Knowledge.Excluded(e.recipe))
                refresh()
            end)
        end
        if #list == 0 then
            root:CreateTitle("None")
        else
            root:CreateDivider()
            root:CreateButton("Clear all", function()
                for _, e in ipairs(list) do ns.Knowledge.SetExcluded(e.recipe, false) end
                refresh()
            end)
        end
    end)
end

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("useTrainer", "Routes: use trainer recipes", ns.RECIPES_TIP, refresh)
    o:Checkbox("useItems", "Routes: use recipe items", ns.RECIPES_TIP, refresh)
    o:Dropdown("minProfit", "Make money: minimum profit", ns.MIN_PROFITS,
        "Hide recipes that make less than this per craft.", refresh)
    o:Checkbox("onlyKnown", "Make money: only recipes I know",
        "List only recipes this character knows.", refresh)
    o:Checkbox("aboveSkill", "Make money: include recipes above my skill",
        "Also list recipes you don't know and can't learn yet at your current skill.", refresh)
    o:Dropdown("reagentSource", "Reagent price source", ns.REAGENT_SOURCES,
        "Which price reagents are bought at (a vendor price is used when cheaper). Buying now: what buying the amount a route needs from the latest scan's listings costs, cheapest first; more than are listed cost the current high. High is the price three quarters of the listed quantity sells at or below.", refresh)
    o:Dropdown("saleSource", "Crafted item price source", ns.SOURCES,
        "Which auction price crafted items sell at. High is the price three quarters of the listed quantity sells at or below.", refresh)
    o:Checkbox("craftReagents", "Craft reagents when cheaper",
        "A reagent this character can craft (a bolt of cloth, say) costs the cheaper of buying it and crafting it from its own reagents, any number of levels down.", refresh)
    local tip = "Count each craft as costing this much more when choosing recipes, so a route with fewer crafts wins over a slightly cheaper one with many. Totals still show real costs."
    perCraftSetting = o:Slider("perCraft", "Routes: fewer crafts", tip, 0, ns.PER_CRAFT_MAX, 10, perCraftLabel, refresh)
    registerPerCraftPopup()
    o:Button("Routes: fewer crafts, exact amount", "Type amount...",
        function() StaticPopup_Show("PROFESSIONPLAN_PERCRAFT") end, "Type the fewer-crafts amount instead of dragging the slider.")
    o:Dropdown("sellCrafted", "Routes: crafted items are sold", ns.SELL_CHOICES,
        "Take what the crafted items fetch off a route's cost, so it picks recipes that sell well. The auction price is after the 5% cut; the vendor price is what a merchant pays. Make money uses the same choice (Best of both when this is Not counted).", refresh)
    o:Dropdown("floodWarn", "Routes: warn when selling more than", ns.FLOOD_WARN,
        "Mark a route step whose crafted items, counted as sold on the auction house, are more than this share of how many the latest scan listed. Selling that many would push the price down, so the step's sales are unlikely.", refresh)
    o:Button("Excluded recipes", "Choose...", function() ns.PickExcluded() end,
        "Untick a recipe you excluded to let routes use it again, or clear them all (right-click a route step to exclude one).")
    o:End()
end)
