-- Settings. Shared helpers, events and settings loading are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    borderColor = "ffff2020",
    glow = true,
    scale = 1.25,
    sound = true,
    soundCooldown = 60,
    debug = false,
    windowPoint = "CENTER",
    windowX = 0,
    windowY = 0,
}

-- "just now" / "5 min ago" / "2 h ago" / "3 d ago".
function ns.Ago(seconds)
    seconds = math.max(0, seconds or 0)
    if seconds < 60 then return "just now" end
    if seconds < 3600 then return math.floor(seconds / 60) .. " min ago" end
    if seconds < 86400 then return math.floor(seconds / 3600) .. " h ago" end
    return math.floor(seconds / 86400) .. " d ago"
end
