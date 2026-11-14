-- /mtt (or /mousetooltip) commands.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/mtt — status",
        "/mtt options — open the options window",
        "/mtt toggle || on || off — tooltips at the cursor",
        "/mtt combat — toggle using the default position in combat",
        "/mtt offset <x> <y> — distance from the cursor in pixels",
    })
end

SLASH_MOUSETOOLTIP1 = "/mtt"
SLASH_MOUSETOOLTIP2 = "/mousetooltip"
SlashCmdList.MOUSETOOLTIP = function(msg)
    local s = ns.settings
    local cmd, arg = msg:lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd == "" or cmd == "status" then
        ns.Print(("cursor tooltips %s, offset %d, %d, default position in combat %s"):format(
            ns.OnOff(s.enabled), s.offsetX, s.offsetY, ns.OnOff(s.defaultInCombat)))
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
    elseif cmd == "toggle" or cmd == "on" or cmd == "off" then
        if cmd == "toggle" then s.enabled = not s.enabled else s.enabled = cmd == "on" end
        ns.Print("cursor tooltips " .. ns.OnOff(s.enabled))
    elseif cmd == "combat" then
        s.defaultInCombat = not s.defaultInCombat
        ns.Print("default position in combat " .. ns.OnOff(s.defaultInCombat))
    elseif cmd == "offset" and arg:match("^%-?%d+%s+%-?%d+$") then
        local x, y = arg:match("^(%-?%d+)%s+(%-?%d+)$")
        s.offsetX = math.max(-200, math.min(200, tonumber(x)))
        s.offsetY = math.max(-200, math.min(200, tonumber(y)))
        ns.Print(("offset %d, %d"):format(s.offsetX, s.offsetY))
    else
        help()
    end
end
