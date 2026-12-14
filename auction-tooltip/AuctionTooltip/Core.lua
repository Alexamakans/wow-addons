-- Settings. Shared helpers, events and settings loading are in Common.lua.
local _, ns = ...
ns.COLOR = "ffd23f"

ns.DEFAULTS = {
    tooltips = true,
    tooltipModifier = "none", -- ns.MODIFIER_CHOICES: show the lines only while this key is held
    sellSource = "weekMed", -- ns.Price sell options, for the Value line
    vendorWhenHigher = true,
    ahCut = true,
}
