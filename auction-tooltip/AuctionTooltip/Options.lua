-- Options window: Esc > Options > AddOns > AuctionTooltip.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("tooltips", "Show auction values in item tooltips",
        "Add the current and 7-day auction house prices, and the stack value, to item tooltips.")
    o:End()
end)
