-- /cp opens the options.
local _, ns = ...

SLASH_CRAFTPLANNER1 = "/cp"
SlashCmdList.CRAFTPLANNER = function()
    ns.Options:Open()
end
