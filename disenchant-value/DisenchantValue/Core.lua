-- Settings. Shared helpers, events and settings loading are in Common.lua.
local _, ns = ...
ns.COLOR = "a335ee"

ns.DEFAULTS = {
    tooltips = true,         -- show in item tooltips
    tooltipModifier = "none", -- modifier that must be held to show prices
    breakdown = true,        -- list the materials under the value
    sellSource = "weekMed",  -- see ns.Price.SELL_SOURCES
    vendorWhenHigher = true, -- use the vendor price when it beats the AH price
    ahCut = true,            -- count AH prices after the AH cut
    learnMin = 10,           -- your own disenchants replace Classic odds from this many
}
