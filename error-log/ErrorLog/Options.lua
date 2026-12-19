-- Options window: Esc > Options > AddOns > ErrorLog.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Button("Error log", "Open", function() ns.Window:Open() end, "The list of saved errors (/errorlog).")
    o:Checkbox("taintLog", "Keep the taint log on",
        "Turns on the game's taint log at every login, so each blocked action's cause "
            .. "is written to Logs\\taint.log in the game folder. Off turns the taint log off.",
        ns.ApplyTaintLog)
    o:End()
end)
