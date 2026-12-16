-- /notes: opens or closes the notes window. Also the key binding (Bindings.xml).
-- /notes account and /notes character open it on that note.
local _, ns = ...

SLASH_NOTES1 = "/notes"
SlashCmdList.NOTES = function(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "account" or msg == "character" then
        ns.Window:Open(msg)
    else
        ns.Window:Toggle()
    end
end

BINDING_HEADER_NOTES = "Notes"
BINDING_NAME_NOTES_TOGGLE = "Open or close the notes window"
function Notes_Toggle() ns.Window:Toggle() end

ns.MinimapButton.Setup({
    icon = "Interface\\Icons\\INV_Misc_Note_01",
    click = "show or hide the notes",
    onClick = function() ns.Window:Toggle() end,
})
