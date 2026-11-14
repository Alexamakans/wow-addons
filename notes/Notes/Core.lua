-- Settings and the saved note. Shared helpers, events and settings loading are in
-- Common.lua.
local _, ns = ...
ns.COLOR = "f0d080"

ns.DEFAULTS = {
    windowPoint = "CENTER",
    windowX = 0,
    windowY = 0,
    windowWidth = 320,
    windowHeight = 400,
}

-- One note for the whole account, like RuneLite's Notes panel.
ns.OnLoaded(function()
    NotesData = NotesData or {}
    NotesData.text = NotesData.text or ""
end)
