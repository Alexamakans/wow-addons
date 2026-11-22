-- Options window: Esc > Options > AddOns > SellPriceEach.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("enabled", "Show the price of one item",
        "Adds the price of one item, faded, after the sell price of a stack in item tooltips.")
    o:End()
end)
