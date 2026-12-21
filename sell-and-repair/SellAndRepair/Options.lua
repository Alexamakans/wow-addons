-- Options window: Esc > Options > AddOns > SellAndRepair.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("autoSell", "Sell automatically",
        "Sell your junk as soon as a merchant opens, without clicking Sell junk. Careful: a merchant buys back only your last 12 sales, so anything sold before those is gone for good.")
    o:Checkbox("autoRepair", "Repair automatically",
        "Repair everything when a merchant who repairs opens, with your own money.")
    o:Dropdown("sellTag", "Sell tag", function() return ns.TagSetting.Choices("Vendor") end,
        "Items with this ItemTags tag are sold along with your greys."
            .. (ns.TagSetting.Available() and "" or " Needs the ItemTags addon; without it only greys are sold."),
        function() if ns.Merchant then ns.Merchant:Refresh() end end)
    o:End()
end)
