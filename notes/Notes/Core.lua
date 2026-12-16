-- Settings and the saved notes (Store.lua). Shared helpers, events and settings loading
-- are in Common.lua.
local _, ns = ...
ns.COLOR = "f0d080"

ns.DEFAULTS = {
    showMinimap = true, -- the minimap button
    minimapAngle = 150, -- where it sits on the minimap's edge (degrees)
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

local function myName()
    return ns.PlayerFullName() or UnitName("player") or "?"
end

-- The realm part of a key. GetRealmName() is empty on Forever, which made every
-- same-named character (one per ruleset) share "First Last-"; the realm number from
-- the GUID tells them apart.
local function myRealm()
    local realm = GetRealmName()
    if type(realm) == "string" and realm ~= "" then return realm end
    return tostring(ns.MyRealmID() or "?")
end

-- This character's key: its full name is only known once logged in.
function ns.Me()
    return ns.Store.Key(myName(), myRealm())
end

ns.On("PLAYER_LOGIN", function()
    if not ns.data then return end
    local me = ns.Me()
    ns.Store.Rekey(ns.data, ns.Store.Key(myName(), ""), me)
    ns.Store.Migrate(ns.data, me, NotesCharacterData)
    NotesCharacterData = nil -- moved into NotesData; no longer saved
end)
