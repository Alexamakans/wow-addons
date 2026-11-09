-- /gath (or /gathering) commands.
local _, ns = ...

-- Accept singular and plural type names.
local TYPE_ALIAS = { herb = "herb", herbs = "herb", ore = "ore", ores = "ore", treasure = "treasure", treasures = "treasure" }
local TRACK = { herb = "trackHerbs", ore = "trackOre", treasure = "trackTreasure" }

local function status()
    ns.Print("switching " .. ns.OnOff(ns.settings.switching) .. " — " .. ns.Tracking:Status())
end

local function help()
    ns.PrintHelp({
        "/gath — status",
        "/gath options — open the options window",
        "/gath toggle || on || off — tracking switching",
        "/gath interval <seconds> — time between switches",
        "/gath moving — only switch while moving",
        "/gath track herb||ore||treasure — include/exclude in the rotation",
        "/gath debug — toggle debug messages",
    })
end

SLASH_GATHERING1 = "/gath"
SLASH_GATHERING2 = "/gathering"
SlashCmdList.GATHERING = function(msg)
    local s = ns.settings
    local cmd, arg = msg:lower():match("^%s*(%S*)%s*(.-)%s*$")
    arg = TYPE_ALIAS[arg] or arg
    if cmd == "" or cmd == "status" then
        status()
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
    elseif cmd == "toggle" or cmd == "on" or cmd == "off" then
        if cmd == "toggle" then s.switching = not s.switching else s.switching = cmd == "on" end
        ns.Print("tracking switching " .. ns.OnOff(s.switching))
    elseif cmd == "interval" and tonumber(arg) then
        s.interval = math.max(2, math.min(60, tonumber(arg)))
        ns.Print("switching every " .. s.interval .. "s")
    elseif cmd == "moving" then
        s.onlyWhileMoving = not s.onlyWhileMoving
        ns.Print("only switch while moving: " .. ns.OnOff(s.onlyWhileMoving))
    elseif cmd == "track" and TRACK[arg] then
        s[TRACK[arg]] = not s[TRACK[arg]]
        ns.Print(arg .. " in the rotation: " .. ns.OnOff(s[TRACK[arg]]))
    elseif cmd == "debug" then
        s.debug = not s.debug
        ns.Print("debug " .. ns.OnOff(s.debug))
    else
        help()
    end
end
