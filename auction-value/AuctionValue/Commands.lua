-- /av (or /auctionvalue): the search window; /av <text> searches; /av scan starts a full
-- scan; /av options opens the options.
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
