-- /skyborne commands.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/skyborne — is it on?",
        "/skyborne toggle || on || off — turn it on or off",
        "/skyborne options — open the options window",
    })
end

SLASH_SKYBORNENODES1 = "/skyborne"
SlashCmdList.SKYBORNENODES = function(msg)
    local s = ns.settings
    local cmd = msg:lower():match("^%s*(.-)%s*$")
    if cmd == "" or cmd == "status" then
        ns.Print("node pins " .. ns.OnOff(s.enabled))
    elseif cmd == "toggle" or cmd == "on" or cmd == "off" then
        if cmd == "toggle" then s.enabled = not s.enabled else s.enabled = cmd == "on" end
        ns.Pins.Refresh()
        ns.Print("node pins " .. ns.OnOff(s.enabled))
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
    else
        help()
    end
end
