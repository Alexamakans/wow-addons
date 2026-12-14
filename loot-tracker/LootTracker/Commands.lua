-- /lt opens the window; /lt <text> opens it searching for a mob, chest or item.
local _, ns = ...

SLASH_LOOTTRACKER1 = "/lt"
SLASH_LOOTTRACKER2 = "/loottracker"
SlashCmdList.LOOTTRACKER = function(msg)
    msg = (msg or ""):match("^%s*(.-)%s*$")
    if msg == "" then
        ns.Window:Toggle()
    else
        ns.Window:Search(msg)
    end
end

-- Prices change after an auction scan.
ns.OnLoaded(function()
    if ns.Price.HasAuction() and type(AuctionValueAPI.OnChange) == "function" then
        AuctionValueAPI.OnChange(function() ns.Window:Refresh() end)
    end
end)
