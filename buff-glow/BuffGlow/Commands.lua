-- /bfg (or /buffglow) commands.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/bfg — status",
        "/bfg toggle — turn the glow on/off",
        "/bfg list — watched and ignored buffs",
        "/bfg ignore <buff> — never glow for a buff (or hover its button and press Ctrl+Alt+Shift)",
        "/bfg unignore <buff> — glow for it again",
        "/bfg forget <buff> — stop watching a buff until it's on you again",
        "/bfg options — open the options window",
    })
end

-- The saved name matching `input` regardless of case, or nil.
local function find(list, input)
    local lower = input:lower()
    for name in pairs(list) do
        if name:lower() == lower then return name end
    end
end

local function sorted(set)
    local list = {}
    for name in pairs(set) do list[#list + 1] = name end
    table.sort(list)
    return list
end

SLASH_BUFFGLOW1 = "/bfg"
SLASH_BUFFGLOW2 = "/buffglow"
SlashCmdList.BUFFGLOW = function(msg)
    local s, d = ns.settings, ns.data
    local cmd, arg = msg:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "" or cmd == "status" then
        local watched, ignored = 0, 0
        for name in pairs(d.learned) do
            if d.ignored[name] then ignored = ignored + 1 else watched = watched + 1 end
        end
        ns.Print(("glow %s, %d buffs watched, %d ignored, glows at %ds left"):format(
            ns.OnOff(s.enabled), watched, ignored, s.expiringSeconds))
    elseif cmd == "toggle" or cmd == "on" or cmd == "off" then
        if cmd == "toggle" then s.enabled = not s.enabled else s.enabled = cmd == "on" end
        ns.Print("glow " .. ns.OnOff(s.enabled))
        ns.Glow.Update()
    elseif cmd == "list" then
        local watched = {}
        for _, name in ipairs(sorted(d.learned)) do
            if not d.ignored[name] then watched[#watched + 1] = name end
        end
        ns.Print("watched: " .. (#watched > 0 and table.concat(watched, ", ") or "none yet"))
        local ignored = sorted(d.ignored)
        ns.Print("ignored: " .. (#ignored > 0 and table.concat(ignored, ", ") or "none"))
    elseif cmd == "ignore" and arg ~= "" then
        local name = find(d.learned, arg) or arg
        d.ignored[name] = true
        ns.Print(("won't glow for %s."):format(name))
        ns.Glow.Update()
    elseif cmd == "unignore" and arg ~= "" then
        local name = find(d.ignored, arg)
        if not name then
            ns.Print(("%s isn't ignored."):format(arg))
            return
        end
        d.ignored[name] = nil
        ns.Print(("glowing for %s again."):format(name))
        ns.Glow.Update()
    elseif cmd == "forget" and arg ~= "" then
        local name = find(d.learned, arg)
        if not name then
            ns.Print(("%s isn't watched."):format(arg))
            return
        end
        d.learned[name] = nil
        ns.Print(("stopped watching %s until it's on you again."):format(name))
        ns.Glow.Update()
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
    else
        help()
    end
end
