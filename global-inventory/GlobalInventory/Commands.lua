-- /gi (or /globalinventory) commands, and the key binding that toggles the window.
local _, ns = ...

BINDING_HEADER_GLOBALINVENTORY = "GlobalInventory"
BINDING_NAME_GLOBALINVENTORY_TOGGLE = "Toggle window"

function GlobalInventory_Toggle()
    ns.Window:Toggle()
end

SLASH_GLOBALINVENTORY1 = "/gi"
SLASH_GLOBALINVENTORY2 = "/globalinventory"
SlashCmdList.GLOBALINVENTORY = function(msg)
    msg = strtrim(msg or "")
    if msg == "" then
        ns.Window:Toggle()
    else
        ns.Window:Open(msg)
    end
end

ns.MinimapButton.Setup({
    icon = "Interface\\Icons\\INV_Misc_Bag_10",
    click = "show or hide the search window",
    onClick = function() ns.Window:Toggle() end,
})
