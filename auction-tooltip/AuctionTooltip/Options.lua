-- Options window: Esc > Options > AddOns > AuctionTooltip.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("tooltips", "Show auction values in item tooltips",
        "Add the current and 7-day auction house prices, and the stack value, to item tooltips.")
    o:Dropdown("tooltipModifier", "Show prices", ns.MODIFIER_CHOICES,
        "Show the price lines always, or only while a key is held. Without the key, tooltips of items with prices say \"Hold Alt for details\".")
    ns.Price.SellOptions(o)
    o:End()
end)
