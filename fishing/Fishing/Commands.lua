-- /fish (or /fishing) commands.
local _, ns = ...

-- Setting toggled by each command word.
local TOGGLES = {
    lure = { "lures", "lures on the fishing key" },
    lures = { "lures", "lures on the fishing key" },
    loot = { "autoLoot", "auto-loot" },
    splash = { "splashBoost", "splash boost" },
    debug = { "debug", "debug" },
}

local function help()
    ns.PrintHelp({
        "/fish — status",
        "/fish options — open the options window",
        "/fish toggle || on || off — one-key fishing",
        "/fish key <key> — the fishing key, e.g. F, G or SHIFT-F",
        "/fish lure — toggle putting on lures with the fishing key",
        "/fish loot — toggle auto-loot",
        "/fish splash — toggle splash boost",
        "/fish stats — this session's catches",
        "/fish reset — clear session stats",
        "/fish debug — toggle debug messages",
    })
end

SLASH_FISHING1 = "/fish"
SLASH_FISHING2 = "/fishing"
SlashCmdList.FISHING = function(msg)
    local s = ns.settings
    local cmd, arg = msg:match("^%s*(%S*)%s*(.-)%s*$")
    cmd, arg = cmd:lower(), arg:upper()
    if cmd == "" or cmd == "status" then
        ns.Print("one-key fishing " .. ns.OnOff(s.enabled) .. " — " .. ns.Fishing:Status())
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
    elseif cmd == "toggle" or cmd == "on" or cmd == "off" then
        if cmd == "toggle" then s.enabled = not s.enabled else s.enabled = cmd == "on" end
        ns.Print("one-key fishing " .. ns.OnOff(s.enabled))
    elseif cmd == "key" and arg:match("^[%u%d%-]+$") and not arg:match("%-$") then
        if InCombatLockdown() then
            ns.Print("can't change the key in combat.")
            return
        end
        s.key = arg
        ns.Print("fishing key: " .. arg)
    elseif TOGGLES[cmd] then
        local key, label = TOGGLES[cmd][1], TOGGLES[cmd][2]
        s[key] = not s[key]
        ns.Print(label .. " " .. ns.OnOff(s[key]))
    elseif cmd == "stats" then
        for i, line in ipairs(ns.Stats:Lines()) do
            if i == 1 then ns.Print(line) else print(line) end
        end
    elseif cmd == "reset" then
        ns.Stats:Reset()
        ns.Print("session stats cleared")
    else
        help()
    end
    ns.Fishing:Refresh()
end
