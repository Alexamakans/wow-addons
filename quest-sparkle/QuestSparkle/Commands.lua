-- /questsparkle (or /qsp) commands.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/questsparkle — status",
        "/questsparkle toggle || on || off — sparkles on quest objects",
        "/questsparkle options — open the options window",
    })
end

SLASH_QUESTSPARKLE1 = "/questsparkle"
SLASH_QUESTSPARKLE2 = "/qsp"
SlashCmdList.QUESTSPARKLE = function(msg)
    local s = ns.settings
    local cmd = (msg:match("^%s*(%S*)") or ""):lower()
    if cmd == "" or cmd == "status" then
        ns.Print("sparkles " .. ns.OnOff(s.enabled))
    elseif cmd == "toggle" or cmd == "on" or cmd == "off" then
        if cmd == "toggle" then s.enabled = not s.enabled else s.enabled = cmd == "on" end
        ns.Print("sparkles " .. ns.OnOff(s.enabled))
        ns.Main.Refresh()
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
    else
        help()
    end
end
