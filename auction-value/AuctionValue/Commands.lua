-- /av (or /auctionvalue) commands.
local _, ns = ...

SLASH_AUCTIONVALUE1 = "/av"
SLASH_AUCTIONVALUE2 = "/auctionvalue"
SlashCmdList.AUCTIONVALUE = function(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "scan" then
        ns.Scanner:Start()
    else
        ns.PrintHelp({ "/av scan  scan the auction house (at the auction house)" })
    end
end
