-- /find <item> (also /vf, /vendorfinder): search and point to the nearest vendor.
-- /find @First Last <item> does it on behalf of another player. Without text it opens or
-- closes the window.
local _, ns = ...

SLASH_VENDORFINDER1 = "/find"
SLASH_VENDORFINDER2 = "/vf"
SLASH_VENDORFINDER3 = "/vendorfinder"
SlashCmdList.VENDORFINDER = function(msg)
    msg = strtrim(msg or "")
    local name, rest = ns.Find.ParseFor(msg)
    if name then
        ns.Window:Find(rest, name)
    elseif msg:match("^@") then
        ns.Window:Hint("Use the full name: /find @First Last <item>")
    elseif msg == "" then
        ns.Window:Toggle()
    else
        ns.Window:Find(msg)
    end
end

ns.MinimapButton.Setup({
    icon = "Interface\\Icons\\INV_Misc_Spyglass_03",
    click = "show or hide the vendor search",
    onClick = function() ns.Window:Toggle() end,
})
