-- Settings and saved CVar state. Shared helpers, events and settings loading
-- are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    enabled = true,     -- the fishing key casts, applies lures and reels in
    key = "F",          -- the fishing key (only taken over while a pole is equipped)
    lures = true,       -- the fishing key puts your best lure on first when the pole has none
    autoLoot = true,    -- loot everything from the bobber
    splashBoost = true, -- full sound effects, no music/ambience while a pole is equipped
    debug = false,
}

ns.OnLoaded(function()
    -- Not settings: the original values of CVars changed while fishing, kept
    -- in saved variables so a /reload mid-session can still restore them.
    FishingState = FishingState or {}
    FishingState.cvars = FishingState.cvars or {}
    ns.state = FishingState
end)
