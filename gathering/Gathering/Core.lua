-- Settings and tracking constants. Shared helpers, events and settings loading
-- are in Common.lua.
local _, ns = ...
ns.COLOR = "7fd47f"

ns.HERB, ns.ORE, ns.TREASURE = "herb", "ore", "treasure"
ns.TYPES = { ns.HERB, ns.ORE, ns.TREASURE }

-- Tracking spells (Find Herbs, Find Minerals, Find Treasure).
ns.TRACK_SPELL = { herb = 2383, ore = 2580, treasure = 2481 }

ns.DEFAULTS = {
    switching = true,           -- rotate the tracking spells below
    trackHerbs = true,          -- include Find Herbs in the rotation
    trackOre = true,            -- include Find Minerals
    trackTreasure = true,       -- include Find Treasure (Dwarf racial)
    interval = 5,               -- seconds between switches
    onlyWhileMoving = false,    -- timer mode: only switch while moving
    debug = false,
}
