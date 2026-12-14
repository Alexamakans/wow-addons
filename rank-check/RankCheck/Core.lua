-- Settings. Shared helpers, events and settings loading are in Common.lua.
local _, ns = ...
ns.COLOR = "7fd47f"

ns.DEFAULTS = {
    marker = true,   -- red arrow on buttons holding a lower rank
    announce = true, -- chat message when a lower rank shows up on your bars
}

ns.OnLoaded(function()
    -- Account-wide: filter = which spells (by name) are checked (ns.Filter: block or allow list).
    RankCheckData = RankCheckData or {}
    ns.data = RankCheckData
    ns.data.filter = ns.data.filter or {}
    ns.filter = ns.Filter.New(ns.data.filter, {
        title = "RankCheck: spells",
        frameName = "RankCheckFilterFrame",
        checkLabel = "Check",
        blockText = "Every spell on your bars is checked, except the unticked ones.",
        allowText = "Only the ticked spells are checked for a higher rank.",
        candidates = function() return ns.Scanner.BarSpells() end,
        onChange = function() ns.Scanner:Schedule() end,
    })
end)
