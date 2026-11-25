-- Settings and constants. Shared helpers, events and settings loading are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    enabled = true,
    showUnconfirmed = true, -- nodes only seen by hovering, not yet confirmed by the racial
    pinSize = 20,
    hoverRange = 80,        -- yards; used until enough hovers are confirmed by the racial
}

ns.C = {
    -- The racials, and the 60-minute buffs they give when cast at a node. Off a node they
    -- give only a 5 s buff (Energized 1270842, Elemental Blessing 1259688).
    RACIALS = { [1259705] = "Read Leyline", [1259686] = "Skysight" },
    NODE_BUFFS = { 1259691, 1270893 }, -- Attuned (Alliance), Charged (Horde)
    BUFF_MIN_DURATION = 60,
    SKYBORNE_RACES = { [95] = true, [96] = true }, -- High Order, Windshaper (ChrRaces)
    -- First line of the node's tooltip in the world. Horde verified 2026-11-24;
    -- Alliance is a guess, not yet checked in game.
    NODE_NAMES = { Horde = "Elemental Convergence", Alliance = "Leyline" },
    RACIAL_NAMES = { Horde = "Skysight", Alliance = "Read Leyline" },
    RACIAL_R = 30, -- the racial finds a node up to about 30 yd away (24 yes, 30 no)
}

ns.OnLoaded(function()
    SkyborneNodesData = ns.Store.Init(SkyborneNodesData or {})
    ns.data = SkyborneNodesData
end)
