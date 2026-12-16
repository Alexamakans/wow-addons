-- /itemlock commands.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/itemlock — show or hide the locked items window",
        "/itemlock options — open the options window",
        "Alt+click an item in your bags to lock or unlock it.",
    })
end

SLASH_ITEMLOCK1 = "/itemlock"
SlashCmdList.ITEMLOCK = function(msg)
    local cmd = msg:lower():match("^%s*(.-)%s*$")
    if cmd == "" then
        if ns.Window then ns.Window:Toggle() end
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
    else
        help()
    end
end

ns.MinimapButton.Setup({
    icon = "Interface\\Icons\\INV_Misc_Key_03",
    click = "show or hide the locked items",
    onClick = function() if ns.Window then ns.Window:Toggle() end end,
})
