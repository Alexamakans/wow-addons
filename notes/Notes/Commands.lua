-- /notes: opens or closes the notes window. Also the key binding (Bindings.xml).
local _, ns = ...

SLASH_NOTES1 = "/notes"
SlashCmdList.NOTES = function() ns.Window:Toggle() end

BINDING_HEADER_NOTES = "Notes"
BINDING_NAME_NOTES_TOGGLE = "Open or close the notes window"
function Notes_Toggle() ns.Window:Toggle() end
