-- /itemtags commands.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/itemtags — configure tags",
        "/itemtags options — open the options window",
        "Click the note button beside the bag sort button, pick a tag, then click items. Esc or right-click stops.",
    })
end

SLASH_ITEMTAGS1 = "/itemtags"
SlashCmdList.ITEMTAGS = function(msg)
    local cmd = msg:lower():match("^%s*(.-)%s*$")
    if cmd == "" then
        if ns.Config then ns.Config:Toggle() end
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
    else
        help()
    end
end
