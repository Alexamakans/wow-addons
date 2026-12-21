-- /lt opens the window; /lt <text> opens it searching for a mob, chest or item;
-- /lt bar shows or hides the gold per hour bar.
local _, ns = ...

SLASH_LOOTTRACKER1 = "/lt"
SLASH_LOOTTRACKER2 = "/loottracker"
SlashCmdList.LOOTTRACKER = function(msg)
    msg = (msg or ""):match("^%s*(.-)%s*$")
    if msg == "" then
        ns.Window:Toggle()
    elseif msg:lower() == "bar" then
        ns.Bar:Toggle()
    else
        ns.Window:Search(msg)
    end
end

-- Prices change after an auction scan.
ns.OnLoaded(function()
    if ns.HasAuction() and type(AuctionValueAPI.OnChange) == "function" then
        AuctionValueAPI.OnChange(function()
            ns.Window:Refresh()
            ns.Bar:Refresh()
        end)
    end
end)

ns.MinimapButton.Setup({
    icon = "Interface\\Icons\\INV_Box_02",
    click = "show or hide the loot window",
    onClick = function() ns.Window:Toggle() end,
})
