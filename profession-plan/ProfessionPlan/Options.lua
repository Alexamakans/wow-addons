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

ns.PER_CRAFT = { { 1, "Off" }, { 10, "10c a craft" }, { 50, "50c a craft" }, { 100, "1s a craft" }, { 500, "5s a craft" } }

-- Copper values for the minimum profit.
ns.MIN_PROFITS = {
    { 0, "None" }, { 1000, "10s" }, { 2500, "25s" }, { 5000, "50s" }, { 10000, "1g" },
    { 25000, "2g 50s" }, { 50000, "5g" }, { 100000, "10g" },
}

local function refresh() if ns.Window then ns.Window:QueueRefresh() end end

local function clearExcluded()
    local n = 0
    for _ in pairs(ns.data.excluded) do n = n + 1 end
    wipe(ns.data.excluded)
    refresh()
    return n
end

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("recipeItems", "Routes may use recipe items",
        "Let leveling routes use recipes taught by a recipe item (a pattern, plans, ...) when a vendor or the auction house has been seen selling it. Its price is added to the route.", refresh)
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
    o:Dropdown("perCraft", "Routes: fewer crafts", ns.PER_CRAFT,
        "Count each craft as costing this much more when choosing recipes, so a route with fewer crafts wins over a slightly cheaper one with many. Totals still show real costs.", refresh)
    o:Dropdown("sellCrafted", "Routes: crafted items are sold", ns.SELL_CHOICES,
        "Take what the crafted items fetch off a route's cost, so it picks recipes that sell well. The auction price is after the 5% cut; the vendor price is what a merchant pays. Make money uses the same choice (Best of both when this is Not counted).", refresh)
    o:Dropdown("floodWarn", "Routes: warn when selling more than", ns.FLOOD_WARN,
        "Mark a route step whose crafted items, counted as sold on the auction house, are more than this share of how many the latest scan listed. Selling that many would push the price down, so the step's sales are unlikely.", refresh)
    o:Button("Excluded recipes", "Clear", clearExcluded,
        "Let routes use every recipe you excluded again (right-click a route step to exclude one).")
    o:End()
end)
