-- Settings and the chosen emotes. Shared helpers, events and settings loading are in
-- Common.lua.
local _, ns = ...
ns.COLOR = "80c0ff"

ns.DEFAULTS = {
    scale = 1,           -- size of the wheel
    tapKeepsOpen = true, -- a quick tap of the key leaves the wheel open for a click
}

ns.MAX_EMOTES = 16

-- Emote tokens (EMOTEn_TOKEN), first one at the top of the wheel, then clockwise.
ns.DEFAULT_EMOTES = { "WAVE", "HELLO", "BYE", "DANCE", "CHEER", "LAUGH", "TRAIN", "POKE" }

-- Account-wide: the same wheel on every character.
ns.OnLoaded(function()
    EmoteWheelData = EmoteWheelData or {}
    if type(EmoteWheelData.emotes) ~= "table" then
        EmoteWheelData.emotes = CopyTable and CopyTable(ns.DEFAULT_EMOTES) or { unpack(ns.DEFAULT_EMOTES) }
    end
    ns.data = EmoteWheelData
end)

-- Shown in the Key Bindings window (Bindings.xml).
BINDING_HEADER_EMOTEWHEEL = "EmoteWheel"
BINDING_NAME_EMOTEWHEEL_OPEN = "Emote wheel (hold, release on an emote)"
