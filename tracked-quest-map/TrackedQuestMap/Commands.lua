-- /qm (or /questmap; /tqm and /trackedquestmap from before the rename) commands.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/qm — status",
        "/qm toggle || on || off — only show tracked quests on the world map",
        "/qm zoomed — quest markers on the continent and world maps on or off",
        "/qm options — open the options window",
        "/way [zone] 45.2 63.8 — put the map pin at coordinates (/way clear removes it)",
    })
end

local function status()
    ns.Print("quests on zoomed-out maps " .. ns.OnOff(ns.settings.zoomedOut)
        .. ", only tracked quests " .. ns.OnOff(ns.settings.enabled))
end

SLASH_TRACKEDQUESTMAP1 = "/qm"
SLASH_TRACKEDQUESTMAP2 = "/questmap"
SLASH_TRACKEDQUESTMAP3 = "/tqm"
SLASH_TRACKEDQUESTMAP4 = "/trackedquestmap"
SlashCmdList.TRACKEDQUESTMAP = function(msg)
    local cmd = msg:lower():match("^%s*(.-)%s*$")
    if cmd == "" or cmd == "status" then
        status()
    elseif cmd == "toggle" or cmd == "on" or cmd == "off" then
        local on
        if cmd == "toggle" then on = not ns.settings.enabled else on = cmd == "on" end
        ns.Map.SetEnabled(on)
        status()
    elseif cmd == "zoomed" then
        ns.Map.SetZoomedOut(not ns.settings.zoomedOut)
        status()
    elseif cmd == "debug" then
        local d = ns.Map.debug
        ns.Print(("installed %s, map providers %s, map hooks %d, filter button %s, toggle %s, menu built %d times"):format(
            tostring(d.installed), tostring(d.providers), d.hooked, tostring(d.filterButton),
            tostring(d.toggle), d.menuCalls))
        ns.Print(("map %s: %d zones, %d quest markers added"):format(
            tostring(WorldMapFrame and WorldMapFrame:GetMapID()), d.zones, d.added))
        if d.installError then ns.Print("install error: " .. d.installError) end
        if d.menuError then ns.Print("menu error: " .. d.menuError) end
        if d.refreshError then ns.Print("refresh error: " .. d.refreshError) end
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
    else
        help()
    end
end
