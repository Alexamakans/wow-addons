-- Settings and the saved store. The realm+faction group (ns.Group), shared
-- helpers, events and settings loading are in Common.lua.
local _, ns = ...
ns.COLOR = "ffd23f"

ns.DEFAULTS = { autoScan = true, keepLadders = true, windowPoint = "CENTER", windowX = 0, windowY = 0 }

ns.Now = time

ns.OnLoaded(function()
    AuctionValueData = AuctionValueData or {}
    ns.db = ns.DB.New(AuctionValueData)
    ns.db:Prune(ns.Now())
end)
