-- Options window: Esc > Options > AddOns > AuctionValue.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("autoScan", "Scan automatically when the auction house opens",
        "Start a full scan when you open the auction house, if the scan cooldown is over.")
    o:End()
end)
