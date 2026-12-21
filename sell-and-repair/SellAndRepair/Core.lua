-- Settings. Shared helpers, events and settings loading are in Common.lua.
local _, ns = ...
ns.COLOR = "e0b050"

ns.DEFAULTS = {
    autoSell = false,  -- sell the junk as soon as a merchant opens
    autoRepair = true, -- repair everything (own money) when a merchant opens
    sellTag = 0,       -- ItemTags tag that is sold too (ns.TagSetting: 0 = named "Vendor", -1 = none)
}
