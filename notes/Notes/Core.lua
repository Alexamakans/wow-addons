-- Settings and the saved notes (Store.lua). Shared helpers, events and settings loading
-- are in Common.lua.
local _, ns = ...
ns.COLOR = "f0d080"

ns.DEFAULTS = {
    windowPoint = "CENTER",
    windowX = 0,
    windowY = 0,
    windowWidth = 320,
    windowHeight = 400,
    tab = "account", -- the note shown: "account" or "character"
}

ns.OnLoaded(function()
    NotesData = ns.Store.Init(NotesData or {})
    ns.data = NotesData
end)

-- This character's key: its full name is only known once logged in.
function ns.Me()
    local name = ns.PlayerFullName() or UnitName("player") or "?"
    return ns.Store.Key(name, GetRealmName() or "?")
end

ns.On("PLAYER_LOGIN", function()
    if not ns.data then return end
    ns.Store.Migrate(ns.data, ns.Me(), NotesCharacterData)
    NotesCharacterData = nil -- moved into NotesData; no longer saved
end)
