local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    ns.MinimapButton.Checkbox(o)
    ns.Price.SellOptions(o, function() ns.Window:Refresh() end)
    o:Checkbox("showBar", "Show the gold per hour bar",
        "A small bar with what this farming session earns per hour, and your free bag space (/lt bar).",
        function() ns.Bar:SetShown(ns.settings.showBar) end)
    o:Button("Loot window", "Open", function() ns.Window:Toggle() end, "Open the LootTracker window (/lt).")
    o:End()
end)
