-- Settings and the saved log. Shared helpers, events and settings loading are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    debug = false,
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
    -- Task 3: when db.rulesVersion ~= ns.Summary.RULES_VERSION, call ns.Summary.Rebuild() here.
end)

-- Options window: Esc > Options > AddOns > PvPLog.
ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("debug", "Debug messages", "Print what the addon records to chat, for troubleshooting.")
    o:End()
end)
