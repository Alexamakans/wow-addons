-- Settings and the saved buff lists. Shared helpers, events and settings
-- loading are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    enabled = true,
    expiringSeconds = 60, -- glow when a buff has this long left, or less
}

-- A buff is learned when it lasts at least this long: shorter ones (Evasion,
-- shields) are cooldowns, not buffs to keep up.
ns.MIN_BUFF_DURATION = 60

ns.OnLoaded(function()
    -- Account-wide, by buff name:
    --   learned[name] = true  buffs your buttons have put on you (watched)
    --   ignored[name] = true  the blacklist: never glow for these
    BuffGlowData = BuffGlowData or {}
    ns.data = BuffGlowData
    ns.data.learned = ns.data.learned or {}
    ns.data.ignored = ns.data.ignored or {}
end)
