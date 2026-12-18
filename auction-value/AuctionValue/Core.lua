-- Settings, the saved store and the neutral auction house group. The realm+faction
-- group (ns.Group), shared helpers, events and settings loading are in Common.lua.
local _, ns = ...
ns.COLOR = "ffd23f"

ns.DEFAULTS = {
    showMinimap = true, -- the minimap button
    minimapAngle = 245, -- where it sits on the minimap's edge (degrees)
    autoScan = true, keepLadders = true, shoppingMerge = true, windowPoint = "CENTER", windowX = 0, windowY = 0,
}

ns.Now = time

-- Neutral auction houses (Booty Bay, Gadgetzan, Everlook) are shared by both factions,
-- so their prices go in one group per realm: "<realm id>-Neutral".
function ns.NeutralGroup()
    return ns.GroupOf(ns.MyRealmID(), "Neutral")
end

-- Your faction's group, or the neutral one.
function ns.MarketGroup(neutral)
    if neutral then return ns.NeutralGroup() end
    return ns.Group()
end

ns.OnLoaded(function()
    AuctionValueData = AuctionValueData or {}
    ns.db = ns.DB.New(AuctionValueData)
    ns.lists = ns.Lists.New(AuctionValueData)
    ns.db:Prune(ns.Now())
end)
