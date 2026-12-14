-- /bfg (or /buffglow) commands.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/bfg — status",
        "/bfg toggle — turn the glow on/off",
        "/bfg list — the buff list: tick which buffs glow, or switch to only-these mode",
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

SLASH_BUFFGLOW1 = "/bfg"
SLASH_BUFFGLOW2 = "/buffglow"
SlashCmdList.BUFFGLOW = function(msg)
    local s, d = ns.settings, ns.data
    local cmd, arg = msg:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "" or cmd == "status" then
        local watched, glowing = 0, 0
        for name in pairs(d.learned) do
            watched = watched + 1
            if ns.filter:Allows(name) then glowing = glowing + 1 end
        end
        ns.Print(("glow %s, %d of %d watched buffs glow, at %ds left"):format(
            ns.OnOff(s.enabled), glowing, watched, s.expiringSeconds))
    elseif cmd == "toggle" or cmd == "on" or cmd == "off" then
        if cmd == "toggle" then s.enabled = not s.enabled else s.enabled = cmd == "on" end
        ns.Print("glow " .. ns.OnOff(s.enabled))
        ns.Glow.Update()
    elseif cmd == "list" or cmd == "buffs" then
        ns.filter:Toggle()
    elseif cmd == "ignore" and arg ~= "" then
        local name = find(d.learned, arg) or ns.filter:Find(arg) or ns.Filter.ParseName(arg)
        ns.filter:SetAllowed(name, false)
        ns.Print(("won't glow for %s."):format(name))
    elseif cmd == "unignore" and arg ~= "" then
        local name = find(d.learned, arg) or ns.filter:Find(arg) or ns.Filter.ParseName(arg)
        if ns.filter:Allows(name) then
            ns.Print(("%s already glows."):format(name))
            return
        end
        ns.filter:SetAllowed(name, true)
        ns.Print(("glowing for %s again."):format(name))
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
