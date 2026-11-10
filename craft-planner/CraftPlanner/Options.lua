-- Options window: Esc > Options > AddOns > CraftPlanner.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("prices", "Show reagent prices and the craft tree",
        "Show prices on the profession window's reagent rows, with a buy/craft choice per reagent.", ns.Refresh)
    o:Checkbox("reagentExtra", "Show (+x) on profession reagents",
        "Next to a reagent, show how many more copies this group owns in this character's bank and mail and in other characters' bags, bank and mail. Equipped items are not counted.", ns.Refresh)
    o:Checkbox("recipeExtra", "Show (+x) in the recipe list",
        "Next to a recipe, show how many more crafts your group's stock allows than this character can make.", ns.Refresh)
    o:Dropdown("source", "Price source", {
        { "curLow", "Current low" },
        { "curMed", "Current median" },
        { "weekLow", "7-day low" },
        { "weekMed", "7-day median" },
    }, "Which auction price is used for reagents and the crafted item.", ns.Refresh)
    o:End()
end)
