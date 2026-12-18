-- /errorlog (or /elog) opens the log window.
local _, ns = ...

SLASH_ERRORLOG1 = "/errorlog"
SLASH_ERRORLOG2 = "/elog"
SlashCmdList.ERRORLOG = function()
    ns.Window:Toggle()
end
