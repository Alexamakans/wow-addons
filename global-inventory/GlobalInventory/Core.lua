-- Settings, the saved item store and the current character. Shared helpers, events
-- and settings loading are in Common.lua.
local _, ns = ...
ns.COLOR = "7fd4ff"

ns.DEFAULTS = {
    tooltips = true,
    tooltipModifier = "none", -- ns.MODIFIER_CHOICES: show the counts only while this key is held
    showAltBound = false, -- the window lists other characters' soulbound items
    showMinimap = true,
    bagGoldTotal = true, -- the trade group's total gold in the bags' money box
    bagGoldTooltip = true, -- hovering the bags' money lists every character's gold
    minimapAngle = 225,
    windowPoint = "CENTER",
    windowX = 0,
    windowY = 0,
}

function ns.Now()
    return time()
end

ns.OnLoaded(function()
    GlobalInventoryData = GlobalInventoryData or {}
    ns.store = ns.Store.New(GlobalInventoryData)
    ns.guid = UnitGUID("player")
    local _, class = UnitClass("player")
    ns.store:UpdateCharacter(ns.guid, {
        name = UnitName("player"),
        surname = select(2, UnitName("player")),
        realmName = GetRealmName(),
        faction = UnitFactionGroup("player"),
        class = class,
    })
    ns.group = ns.store:GroupOf(ns.guid)
end)
