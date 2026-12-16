-- Settings and the chosen emotes. Shared helpers, events and settings loading are in
-- Common.lua.
local _, ns = ...
ns.COLOR = "80c0ff"

ns.DEFAULTS = {
    showMinimap = true, -- the minimap button
    minimapAngle = 25, -- where it sits on the minimap's edge (degrees)
    scale = 1,           -- size of the wheel
    tapKeepsOpen = true, -- a quick tap of the key leaves the wheel open for a click
}

ns.MAX_EMOTES = 16

-- Emote tokens (EMOTEn_TOKEN), first one at the top of the wheel, then clockwise.
ns.DEFAULT_EMOTES = { "WAVE", "HELLO", "BYE", "DANCE", "CHEER", "LAUGH", "TRAIN", "POKE" }

ns.MAX_WHEELS = 4

-- One key binding per wheel slot (Bindings.xml).
ns.WHEEL_ACTIONS = { "EMOTEWHEEL_OPEN", "EMOTEWHEEL_OPEN2", "EMOTEWHEEL_OPEN3", "EMOTEWHEEL_OPEN4" }

-- Shown in the Key Bindings window (Bindings.xml).
BINDING_HEADER_EMOTEWHEEL = "EmoteWheel"
