-- /kos (also /killonsight): the list window, options, and adding a player.
local _, ns = ...

local function help()
    ns.PrintHelp({
        "/kos — open or close the list window",
        "/kos add <First Last> [reason] — tag a player",
        "/kos options — open the options window",
        "/kos import-old — copy the list from before lists were per ruleset and faction",
    })
end

SLASH_KILLONSIGHT1 = "/kos"
SLASH_KILLONSIGHT2 = "/killonsight"
SlashCmdList.KILLONSIGHT = function(msg)
    msg = strtrim(msg or "")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()
    if msg == "" then
        ns.Window:Toggle()
    elseif cmd == "options" then
        ns.Options:Open()
    elseif cmd == "add" then
        local name, reason = ns.SplitLeadingName(rest)
        if not (name and ns.Store.Key(name)) then
            ns.Print("use a full name: /kos add First Last [reason]")
            return
        end
        ns.Store:Tag(name, ns.Codec.CapReason(reason or ""))
    elseif cmd == "import-old" then
        ns.Print(("%d players copied into this ruleset and faction's list."):format(ns.Store:ImportLegacy()))
    else
        help()
    end
end

ns.MinimapButton.Setup({
    icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
    click = "show or hide the kill-on-sight list",
    onClick = function() ns.Window:Toggle() end,
})
