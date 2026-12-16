local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    ns.MinimapButton.Checkbox(o)
    ns.Price.SellOptions(o, function() ns.Window:Refresh() end)
    o:Button("Loot window", "Open", function() ns.Window:Toggle() end, "Open the LootTracker window (/lt).")
    o:End()
end)
