-- /find <item> (also /vf, /vendorfinder): search and point to the nearest vendor.
-- Without text it opens or closes the window.
local _, ns = ...

SLASH_VENDORFINDER1 = "/find"
SLASH_VENDORFINDER2 = "/vf"
SLASH_VENDORFINDER3 = "/vendorfinder"
SlashCmdList.VENDORFINDER = function(msg)
    msg = strtrim(msg or "")
    if msg == "" then
        ns.Window:Toggle()
    else
        ns.Window:Find(msg)
    end
end
