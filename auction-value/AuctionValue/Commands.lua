-- /av (or /auctionvalue) opens the options; /av scan starts a full scan.
local _, ns = ...

SLASH_AUCTIONVALUE1 = "/av"
SLASH_AUCTIONVALUE2 = "/auctionvalue"
SlashCmdList.AUCTIONVALUE = function(msg)
    if strtrim(msg or ""):lower() == "scan" then
        ns.Scanner:Start()
    else
        ns.Options:Open()
    end
end
