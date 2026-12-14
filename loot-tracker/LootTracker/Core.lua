-- Settings and the saved loot store. Shared helpers, events and settings loading are
-- in Common.lua.
local _, ns = ...
ns.COLOR = "e8c060"

ns.DEFAULTS = {
    priceSource = "ahMed",  -- see Price.SOURCES
    vendorWhenHigher = true, -- use the vendor price when it beats the AH price after the cut
    allCharacters = false,  -- window: every character's loot, not just this one's
    sessionOnly = false,    -- window: this session only
    windowPoint = "CENTER",
    windowX = 0,
    windowY = 0,
}

ns.OnLoaded(function()
    ns.Price.Migrate(ns.settings)
    LootTrackerDB = LootTrackerDB or {}
    ns.store = ns.Store.New(LootTrackerDB)
    ns.session = ns.Store.New({})
    LootTrackerDB.filter = LootTrackerDB.filter or {}
    ns.filter = ns.ItemFilter.New(LootTrackerDB.filter)
end)
