-- Settings and the saved loot store. Shared helpers, events and settings loading are
-- in Common.lua.
local _, ns = ...
ns.COLOR = "e8c060"

ns.DEFAULTS = {
    priceSource = "best",   -- see Price.SOURCES
    allCharacters = false,  -- window: every character's loot, not just this one's
    sessionOnly = false,    -- window: this session only
    windowPoint = "CENTER",
    windowX = 0,
    windowY = 0,
}

ns.OnLoaded(function()
    LootTrackerDB = LootTrackerDB or {}
    ns.store = ns.Store.New(LootTrackerDB)
    ns.session = ns.Store.New({})
end)
