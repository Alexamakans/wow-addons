-- /pvplog toggles the window.
local _, ns = ...

SLASH_PVPLOG1 = "/pvplog"
SlashCmdList.PVPLOG = function()
    ns.Window:Toggle()
end
