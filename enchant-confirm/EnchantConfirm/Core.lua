-- Skips the "Do you want to replace this enchant?" question when enchanting from the
-- profession window, if the player turned it off. The game asks through the
-- REPLACE_TRADESKILL_ENCHANT event: Blizzard shows the REPLACE_TRADESKILL_ENCHANT popup,
-- whose Yes calls C_Item.ReplaceTradeskillEnchant(). Verified in game (2026-12-13):
-- calling it from an addon's event handler replaces the enchant, and Blizzard's handler
-- has already shown the popup by then, so hiding it here works.
-- Enchanting through the trade window (TRADE_REPLACE_ENCHANT, someone else's item) and
-- items that enchant (REPLACE_ENCHANT) still always ask.
local _, ns = ...
ns.COLOR = "a335ee"

ns.DEFAULTS = {
    skip = false, -- true: replace enchants without asking
}

ns.On("REPLACE_TRADESKILL_ENCHANT", function()
    if not (ns.settings and ns.settings.skip) then return end
    StaticPopup_Hide("REPLACE_TRADESKILL_ENCHANT")
    C_Item.ReplaceTradeskillEnchant()
end)

-- Called by the options and the tick so both show the same thing.
ns.changed = {}
function ns.SetSkip(on)
    ns.settings.skip = on and true or false
    for _, fn in ipairs(ns.changed) do fn() end
end
