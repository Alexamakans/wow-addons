-- Options window: Esc > Options > AddOns > ErrorLog.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Button("Error log", "Open", function() ns.Window:Open() end, "The list of saved errors (/errorlog).")
    o:End()
end)
