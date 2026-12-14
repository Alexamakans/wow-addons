local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Dropdown("priceSource", "Value items at", ns.Price.SOURCES,
        "How loot is valued. Auction prices come from the AuctionValue addon (scan at the auction house); an item with no auction price uses its vendor price.",
        function() ns.Window:Refresh() end)
    o:Checkbox("vendorWhenHigher", "Use vendor price when higher",
        "Weigh the auction price, less the 5% auction house cut, against what a vendor pays, and use the higher one.",
        function() ns.Window:Refresh() end)
    o:Button("Loot window", "Open", function() ns.Window:Toggle() end, "Open the LootTracker window (/lt).")
    o:End()
end)
