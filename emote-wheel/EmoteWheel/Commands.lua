-- /emotewheel (also /ewheel): opens or closes the emote picker.
local _, ns = ...

SLASH_EMOTEWHEEL1 = "/emotewheel"
SLASH_EMOTEWHEEL2 = "/ewheel"
SlashCmdList.EMOTEWHEEL = function()
    ns.Editor:Toggle()
end
