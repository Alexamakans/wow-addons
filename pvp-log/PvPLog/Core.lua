-- Settings and the saved log. Shared helpers, events and settings loading are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    showMinimap = true, -- the minimap button
    minimapAngle = 190, -- where it sits on the minimap's edge (degrees)
    windowPoint = "CENTER",
    windowX = 0,
    windowY = 0,
}

ns.OnLoaded(function()
    PvPLogDB = PvPLogDB or {}
    local db = PvPLogDB
    db.version = db.version or 1
    db.encounters = db.encounters or {}
    db.tallies = db.tallies or {}
    ns.db = db
    if db.rulesVersion ~= ns.Summary.RULES_VERSION then ns.Summary.Rebuild() end
end)

-- Options window: Esc > Options > AddOns > PvPLog.
ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    ns.MinimapButton.Checkbox(o)
    o:Button("PvP log", "Open", function() ns.Window:Toggle() end, "Shows your encounter log (/pvplog).")
    o:End()
end)
