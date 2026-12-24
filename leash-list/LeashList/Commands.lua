-- /leashlist: turns the list on or off; /leashlist options opens the options.
local _, ns = ...

SLASH_LEASHLIST1 = "/leashlist"
SlashCmdList.LEASHLIST = function(msg)
    if msg:lower():match("^%s*(.-)%s*$") == "options" then
        ns.Options:Open()
        return
    end
    ns.settings.enabled = not ns.settings.enabled
    ns.Refresh()
end
