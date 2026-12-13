-- /pplates (or /partyplates) commands.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/pplates — status",
        "/pplates border — toggle the border",
        "/pplates color <RRGGBB> — border colour as hex, e.g. ffd100 (gold) or 00ff66",
        "/pplates class — toggle class-coloured health bars",
        "/pplates top — toggle drawing party members' plates on top",
        "/pplates size <100-300> — party members' plate size in percent",
        "/pplates options — open the options window",
    })
end

SLASH_PARTYPLATES1 = "/pplates"
SLASH_PARTYPLATES2 = "/partyplates"
SlashCmdList.PARTYPLATES = function(msg)
    local s = ns.settings
    local cmd, arg = msg:lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd == "" or cmd == "status" then
        ns.Print(("border %s (|c%s%s|r), class colours %s, on top %s, size %d%%"):format(
            ns.OnOff(s.border), s.borderColor, s.borderColor:sub(3), ns.OnOff(s.classColors), ns.OnOff(s.onTop),
            math.floor(s.scale * 100 + 0.5)))
    elseif cmd == "border" then
        s.border = not s.border
        ns.Print("border " .. ns.OnOff(s.border))
        ns.Plates.UpdateAll()
    elseif cmd == "class" or cmd == "classcolors" then
        s.classColors = not s.classColors
        ns.Print("class-coloured health bars " .. ns.OnOff(s.classColors))
        ns.Plates.UpdateAll()
    elseif cmd == "color" or cmd == "colour" then
        if not ns.ParseColor(arg) then
            ns.Print("give the colour as hex, e.g. /pplates color ffd100")
            return
        end
        s.borderColor = "ff" .. arg:gsub("^#", ""):sub(-6)
        ns.Print(("border colour |c%s%s|r"):format(s.borderColor, s.borderColor:sub(3)))
        ns.Plates.UpdateAll()
    elseif cmd == "top" then
        s.onTop = not s.onTop
        ns.Print("party members' plates on top " .. ns.OnOff(s.onTop))
        ns.Plates.UpdateAll()
    elseif cmd == "size" and tonumber(arg) then
        s.scale = math.max(100, math.min(300, tonumber(arg))) / 100
        ns.Print(("size %d%%"):format(math.floor(s.scale * 100 + 0.5)))
        ns.Plates.UpdateAll()
    elseif cmd == "debug" then
        local lines = ns.Plates.Describe()
        ns.Print(("%d nameplates (strata/level):"):format(#lines))
        for _, line in ipairs(lines) do print("  " .. line) end
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
    else
        help()
    end
end
