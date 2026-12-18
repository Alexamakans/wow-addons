-- /av (or /auctionvalue): the search window; /av <text> searches; /av scan starts a full
-- scan; /av list <name> opens that shopping list; /av options opens the options.
local _, ns = ...

SLASH_AUCTIONVALUE1 = "/av"
SLASH_AUCTIONVALUE2 = "/auctionvalue"
SlashCmdList.AUCTIONVALUE = function(msg)
    msg = strtrim(msg or "")
    local word = msg:lower()
    if word == "scan" then
        ns.Scanner:Start()
    elseif word == "options" then
        ns.Options:Open()
    elseif word:match("^list%s") or word == "list" then
        local name = strtrim(msg:sub(5))
        if not ns.Window:OpenList(name) then
            ns.Print(name == "" and "Say which list: /av list <name>." or ('No shopping list called "%s".'):format(name))
        end
    elseif msg == "" then
        ns.Window:Toggle()
    else
        ns.Window:Open(msg)
    end
end

ns.MinimapButton.Setup({
    icon = "Interface\\Icons\\INV_Misc_Coin_02",
    click = "show or hide the price search",
    onClick = function() ns.Window:Toggle() end,
})
