-- /trainer (or /trainerplan) commands.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/trainer — what you can train now and at the next levels",
        "/trainer show — open the trainer window",
        "/trainer <level> — what the trainer teaches at a level",
        "/trainer <from>-<to> — every level in a range",
        "/trainer all — every level",
        "/trainer announce — toggle the level-up message",
        "/trainer panel — toggle the \"Train now\" panel (move it in Edit Mode)",
        "/trainer panel reset — put the panel back where it started",
        "/trainer panel next — toggle showing the next level's spells in the panel",
        "/trainer forget — delete the saved data for your class",
        "/trainer options — open the options window",
    })
end

local function show(lines)
    if not lines then
        ns.Print(("no trainer data for %s yet. Visit your class trainer once."):format(UnitClass("player")))
        return
    end
    for i, line in ipairs(lines) do
        if i == 1 then ns.Print(line) else print("  " .. line) end
    end
end

SLASH_TRAINERPLAN1 = "/trainer"
SLASH_TRAINERPLAN2 = "/trainerplan"
SlashCmdList.TRAINERPLAN = function(msg)
    local cmd = msg:lower():match("^%s*(.-)%s*$")
    local from, to = cmd:match("^(%d+)%s*%-%s*(%d+)$")
    if cmd == "" then
        show(ns.Plan.Summary(UnitLevel("player")))
    elseif cmd:match("^%d+$") then
        show(ns.Plan.Levels(tonumber(cmd), tonumber(cmd)))
    elseif from then
        show(ns.Plan.Levels(tonumber(from), tonumber(to)))
    elseif cmd == "show" or cmd == "window" then
        ns.Window:Toggle()
    elseif cmd == "all" then
        show(ns.Plan.Levels(1, math.huge))
    elseif cmd == "announce" then
        ns.settings.announce = not ns.settings.announce
        ns.Print("level-up message " .. ns.OnOff(ns.settings.announce))
    elseif cmd == "panel" then
        ns.settings.showPanel = not ns.settings.showPanel
        ns.Print("\"Train now\" panel " .. ns.OnOff(ns.settings.showPanel))
        ns.Panel:Refresh()
    elseif cmd == "panel reset" then
        ns.Panel:ResetPosition()
        ns.Print("\"Train now\" panel moved back to its starting place")
    elseif cmd == "panel next" then
        ns.settings.panelShowNext = not ns.settings.panelShowNext
        ns.Print("next level's spells in the panel " .. ns.OnOff(ns.settings.panelShowNext))
        ns.Panel:Refresh()
    elseif cmd == "forget" then
        ns.data[ns.Class()] = nil
        ns.Print(("deleted the saved trainer data for %s."):format(UnitClass("player")))
        ns.Window:Refresh()
        ns.Panel:Refresh()
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
    else
        help()
    end
end

ns.MinimapButton.Setup({
    icon = "Interface\\Icons\\INV_Misc_Book_11",
    click = "show or hide the trainer window",
    onClick = function() ns.Window:Toggle() end,
})
