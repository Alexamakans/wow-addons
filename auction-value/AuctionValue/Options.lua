-- Options window: Esc > Options > AddOns > AuctionValue.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    ns.MinimapButton.Checkbox(o)
    o:Checkbox("autoScan", "Scan when the AH opens",
        "Start a full scan when you open the auction house, if the scan cooldown is over.")
    o:Checkbox("keepLadders", "Keep price ladders",
        "Remember every price level of the latest scan, so other addons can price buying a given amount exactly.",
        function()
            if ns.settings.keepLadders or not ns.db then return end
            for group in pairs(ns.db.data.groups) do ns.db:ClearLadders(group) end
        end)
    o:Checkbox("shoppingMerge", "Merge rows per item",
        "At the auction house, show one row per item with what each list and the craft queue needs. Untick for a separate row for each.",
        function() ns.API.ShoppingChanged() end)
    o:End()
end)
