-- /kos (also /killonsight): the list window, options, and adding a player.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/kos — open or close the list window",
        "/kos add <First Last> [reason] — tag a player",
        "/kos options — open the options window",
    })
end

SLASH_KILLONSIGHT1 = "/kos"
SLASH_KILLONSIGHT2 = "/killonsight"
SlashCmdList.KILLONSIGHT = function(msg)
    msg = strtrim(msg or "")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()
    if msg == "" then
        ns.Window:Toggle()
    elseif cmd == "options" then
        ns.Options:Open()
    elseif cmd == "add" then
        local name, reason = ns.SplitLeadingName(rest)
        if not (name and ns.Store.Key(name)) then
            ns.Print("use a full name: /kos add First Last [reason]")
            return
        end
        ns.Store:Tag(name, ns.Codec.CapReason(reason or ""))
    else
        help()
    end
end
