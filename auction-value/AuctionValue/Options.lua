-- Options window: Esc > Options > AddOns > AuctionValue.
local _, ns = ...

local function refreshCraftPanel()
    ns.CraftPanel:Refresh()
end

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("tooltips", "Show auction values in item tooltips",
        "Add the current and 7-day auction prices to item tooltips.")
    o:Checkbox("verdict", "Show \"Vendor it\" hint",
        "Mark items whose vendor sell price beats the auction median after the 5% cut.")
    o:Checkbox("autoScan", "Scan automatically when the auction house opens",
        "Start a full scan when you open the auction house, if the scan cooldown is over.")
    o:Checkbox("craftPanel", "Show reagent costs in the profession window",
        "Show a panel with the cost of a recipe's reagents and its profit.", refreshCraftPanel)
    o:Dropdown("craftSource", "Crafting price source", {
        { "curLow", "Current low" },
        { "curMed", "Current median" },
        { "weekLow", "7-day low" },
        { "weekMed", "7-day median" },
    }, "Which auction price the crafting panel uses for reagents and the crafted item.", refreshCraftPanel)
    o:End()
end)
