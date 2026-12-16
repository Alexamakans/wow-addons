-- /pp (or /prof, /professionplan): the window; /pp options opens the options.
local _, ns = ...

SLASH_PROFESSIONPLAN1 = "/pp"
SLASH_PROFESSIONPLAN2 = "/prof"
SLASH_PROFESSIONPLAN3 = "/professionplan"
SlashCmdList.PROFESSIONPLAN = function(msg)
    local word = strtrim(msg or ""):lower()
    if word == "options" then
        ns.Options:Open()
    else
        ns.Window:Toggle()
    end
end

ns.MinimapButton.Setup({
    icon = "Interface\\Icons\\INV_Hammer_20",
    click = "show or hide the profession plan",
    onClick = function() ns.Window:Toggle() end,
})
