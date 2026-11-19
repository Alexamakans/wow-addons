-- /zoneinfo commands.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/zoneinfo — is the zone info on?",
        "/zoneinfo toggle || on || off — turn it on or off",
        "/zoneinfo options — open the options window",
    })
end

SLASH_ZONEINFO1 = "/zoneinfo"
SlashCmdList.ZONEINFO = function(msg)
    local s = ns.settings
    local cmd = msg:lower():match("^%s*(.-)%s*$")
    if cmd == "" or cmd == "status" then
        ns.Print("zone info on the world map " .. ns.OnOff(s.enabled))
    elseif cmd == "toggle" or cmd == "on" or cmd == "off" then
        if cmd == "toggle" then s.enabled = not s.enabled else s.enabled = cmd == "on" end
        ns.Print("zone info on the world map " .. ns.OnOff(s.enabled))
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
    else
        help()
    end
end
