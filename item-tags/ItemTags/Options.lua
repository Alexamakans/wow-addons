-- Options window: Esc > Options > AddOns > ItemTags (or /itemtags options).
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("enabled", "Show tags", "Show tag borders and tooltip lines.",
        function() if ns.Bags then ns.Bags:Refresh() end end)
    o:End()
end)
