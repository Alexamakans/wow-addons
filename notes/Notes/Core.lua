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
    tab = "account", -- the note shown: "account" or "character"
}

-- Two notes: one shared by the whole account, one for this character only.
-- ns.notes[tab].text is the note's text.
ns.OnLoaded(function()
    NotesData = NotesData or {}
    NotesData.text = NotesData.text or ""
    NotesCharacterData = NotesCharacterData or {}
    NotesCharacterData.text = NotesCharacterData.text or ""
    ns.notes = { account = NotesData, character = NotesCharacterData }
end)
