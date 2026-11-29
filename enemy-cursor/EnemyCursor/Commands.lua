-- /enemycursor (or /ecursor) commands.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/enemycursor — choose the cursor",
        "/enemycursor toggle || on || off — turn it on or off",
        "/enemycursor test — every unit gets the cursor (for testing) on or off",
        "/enemycursor options — open the options window",
    })
end

SLASH_ENEMYCURSOR1 = "/enemycursor"
SLASH_ENEMYCURSOR2 = "/ecursor"
SlashCmdList.ENEMYCURSOR = function(msg)
    local s = ns.settings
    local cmd = msg:lower():match("^%s*(.-)%s*$")
    if cmd == "" then
        ns.Picker.Toggle()
    elseif cmd == "toggle" or cmd == "on" or cmd == "off" then
        if cmd == "toggle" then s.enabled = not s.enabled else s.enabled = cmd == "on" end
        ns.Print("enemy cursor " .. ns.OnOff(s.enabled))
        ns.Swap.Refresh()
    elseif cmd == "test" then
        s.anyUnit = not s.anyUnit
        ns.Print("every unit (testing) " .. ns.OnOff(s.anyUnit))
        ns.Swap.Refresh()
    elseif cmd == "options" or cmd == "config" then
        ns.Options:Open()
    else
        help()
    end
end
