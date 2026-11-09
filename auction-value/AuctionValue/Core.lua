-- Settings, the saved price store and the current realm+faction group. Shared
-- helpers, events and settings loading are in Common.lua.
local _, ns = ...
ns.COLOR = "ffd23f"

ns.DEFAULTS = {
    tooltips = true,
    verdict = true,
    autoScan = true,
    craftPanel = true,
    craftSource = "weekMed",
}

ns.Now = time

-- "<realm id>-<faction>". Computed on first use and then kept: the GUID can be
-- nil very early after login.
local group
function ns.Group()
    if not group then
        local realm = ns.RealmID(UnitGUID("player"))
        local faction = UnitFactionGroup("player")
        if realm and faction then group = realm .. "-" .. faction end
    end
    return group
end

ns.OnLoaded(function()
    AuctionValueData = AuctionValueData or {}
    ns.db = ns.DB.New(AuctionValueData)
    ns.db:Prune(ns.Now())
end)
