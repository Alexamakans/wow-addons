-- /tpc (or /threatpercent) commands.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/tpc — status",
        "/tpc toggle — show/hide threat on nameplates",
        "/tpc group — toggle showing it only in a group",
        "/tpc left || right — which side of the health bar",
        "/tpc options — open the options window",
    })
end

SLASH_THREATPERCENT1 = "/tpc"
SLASH_THREATPERCENT2 = "/threatpercent"
SlashCmdList.THREATPERCENT = function(msg)
    local s = ns.settings
    local cmd = msg:lower():match("^%s*(.-)%s*$")
    if cmd == "" or cmd == "status" then
        ns.Print(("threat on nameplates %s, only in a group %s, %s of the health bar"):format(
            ns.OnOff(s.enabled), ns.OnOff(s.onlyInGroup), s.side:lower()))
        return
    elseif cmd == "toggle" or cmd == "on" or cmd == "off" then
        if cmd == "toggle" then s.enabled = not s.enabled else s.enabled = cmd == "on" end
        ns.Print("threat on nameplates " .. ns.OnOff(s.enabled))
    elseif cmd == "group" then
        s.onlyInGroup = not s.onlyInGroup
        ns.Print("only in a group " .. ns.OnOff(s.onlyInGroup))
    elseif cmd == "left" or cmd == "right" then
        s.side = cmd:upper()
        ns.Print(cmd .. " of the health bar")
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
        return
    else
        help()
        return
    end
    ns.Threat.UpdateAll()
end
