-- /tqm (or /trackedquestmap) commands.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/tqm — status",
        "/tqm toggle || on || off — only show tracked quests on the world map",
        "/tqm options — open the options window",
    })
end

SLASH_TRACKEDQUESTMAP1 = "/tqm"
SLASH_TRACKEDQUESTMAP2 = "/trackedquestmap"
SlashCmdList.TRACKEDQUESTMAP = function(msg)
    local cmd = msg:lower():match("^%s*(.-)%s*$")
    if cmd == "" or cmd == "status" then
        ns.Print("only tracked quests on the world map " .. ns.OnOff(ns.settings.enabled))
    elseif cmd == "toggle" or cmd == "on" or cmd == "off" then
        local on
        if cmd == "toggle" then on = not ns.settings.enabled else on = cmd == "on" end
        ns.Map.SetEnabled(on)
        ns.Print("only tracked quests on the world map " .. ns.OnOff(on))
    elseif cmd == "debug" then
        local d = ns.Map.debug
        ns.Print(("installed %s, map providers %s, map hooks %d, filter button %s, toggle %s, menu built %d times"):format(
            tostring(d.installed), tostring(d.providers), d.hooked, tostring(d.filterButton),
            tostring(d.toggle), d.menuCalls))
        if d.installError then ns.Print("install error: " .. d.installError) end
        if d.menuError then ns.Print("menu error: " .. d.menuError) end
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
    else
        help()
    end
end
