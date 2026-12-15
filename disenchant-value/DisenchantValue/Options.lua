local _, ns = ...

-- Placeholder: Task 5 adds the real options.
ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    ns.Price.SellOptions(o)
    o:End()
end)
