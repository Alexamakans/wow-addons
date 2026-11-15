-- /prof (or /professionplan): the window; /prof options opens the options.
local _, ns = ...

SLASH_PROFESSIONPLAN1 = "/prof"
SLASH_PROFESSIONPLAN2 = "/professionplan"
SlashCmdList.PROFESSIONPLAN = function(msg)
    local word = strtrim(msg or ""):lower()
    if word == "options" then
        ns.Options:Open()
    else
        ns.Window:Toggle()
    end
end
