-- Options window: Esc > Options > AddOns > GlobalInventory.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("tooltips", "Show owned counts in item tooltips",
        "Add a line to item tooltips with how many you own across your characters.")
    o:End()
end)
