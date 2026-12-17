-- /rankcheck (or /rcheck) commands.
local _, ns = ...

local function list()
    local spells = ns.Scanner.OutdatedSpells()
    if #spells == 0 then
        ns.Print("every spell on your action bars is the highest rank you know.")
        return
    end
    ns.Print("higher rank known for:")
    for _, id in ipairs(spells) do print("  " .. ns.Scanner.SpellLabel(id)) end
end

local function upgrade()
    local count, err = ns.Scanner.Upgrade()
    if not count then
        ns.Print(err)
    elseif count == 0 then
        ns.Print("nothing to upgrade.")
    else
        ns.Print(("upgraded %d action button%s to the highest rank."):format(count, count == 1 and "" or "s"))
    end
end

local function help()
    ns.PrintHelp({
        "/rankcheck — list spells on your bars that have a higher rank",
        "/rankcheck upgrade — put the highest rank on every marked button",
        "/rankcheck spells — choose which spells are checked",
        "/rankcheck options — open the options window",
        "/rankcheck marker — toggle the button markers",
        "/rankcheck announce — toggle chat messages",
    })
end

SLASH_RANKCHECK1 = "/rankcheck"
SLASH_RANKCHECK2 = "/rcheck"
SlashCmdList.RANKCHECK = function(msg)
    local s = ns.settings
    local cmd = msg:lower():match("^%s*(%S*)")
    if cmd == "" or cmd == "list" then
        list()
    elseif cmd == "upgrade" then
        upgrade()
    elseif cmd == "spells" or cmd == "filter" then
        ns.filter:Toggle()
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
    elseif cmd == "marker" or cmd == "announce" then
        s[cmd] = not s[cmd]
        ns.Print(cmd .. " " .. ns.OnOff(s[cmd]))
        ns.Scanner:Schedule()
    else
        help()
    end
end
