-- /gi (or /globalinventory) commands.
local _, ns = ...

SLASH_GLOBALINVENTORY1 = "/gi"
SLASH_GLOBALINVENTORY2 = "/globalinventory"
SlashCmdList.GLOBALINVENTORY = function(msg)
    if ns.Window then ns.Window:Open(msg) end
end
