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
    --   filter                which watched buffs glow (ns.Filter: a block or allow list)
    BuffGlowData = BuffGlowData or {}
    ns.data = BuffGlowData
    ns.data.learned = ns.data.learned or {}
    ns.data.filter = ns.data.filter or {}
    -- Before the filter, ignored[name] = true was the block list.
    if ns.data.ignored then
        ns.data.filter.names = ns.data.filter.names or {}
        for name in pairs(ns.data.ignored) do ns.data.filter.names[name] = true end
        ns.data.ignored = nil
    end
    ns.filter = ns.Filter.New(ns.data.filter, {
        title = "BuffGlow: buffs",
        frameName = "BuffGlowFilterFrame",
        checkLabel = "Glow",
        blockText = "Every watched buff glows, except the unticked ones.",
        allowText = "Only the ticked buffs glow. Others are still watched, but never glow.",
        candidates = function()
            local list = {}
            for name in pairs(ns.data.learned) do list[#list + 1] = { name = name, note = "watched" } end
            return list
        end,
        onChange = function() ns.Glow.Update() end,
    })
end)
