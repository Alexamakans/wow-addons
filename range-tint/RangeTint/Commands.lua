-- /rangetint (or /rtint) commands.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/rangetint — status",
        "/rangetint toggle — turn the tint on or off",
        "/rangetint options — open the options window",
    })
end

SLASH_RANGETINT1 = "/rangetint"
SLASH_RANGETINT2 = "/rtint"
SlashCmdList.RANGETINT = function(msg)
    local s = ns.settings
    local cmd = msg:lower():match("^%s*(.-)%s*$")
    if cmd == "" or cmd == "status" then
        ns.Print("out-of-range tint " .. ns.OnOff(s.enabled))
    elseif cmd == "toggle" or cmd == "on" or cmd == "off" then
        if cmd == "toggle" then s.enabled = not s.enabled else s.enabled = cmd == "on" end
        ns.Print("out-of-range tint " .. ns.OnOff(s.enabled))
        ns.Range.Clear()
        ns.Range.Refresh()
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
    else
        help()
    end
end
