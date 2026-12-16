-- Options window: Esc > Options > AddOns > ItemLock (or /itemlock options).
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    ns.MinimapButton.Checkbox(o)
    o:Checkbox("enabled", "Protect locked items",
        "Show padlocks on locked items and block right-clicking them while a vendor is open.",
        function() if ns.Bags then ns.Bags:Refresh() end end)
    o:Button("Locked items", "Open", function() if ns.Window then ns.Window:Toggle() end end,
        "The list of locked items, where you can unlock them.")
    o:End()
end)
