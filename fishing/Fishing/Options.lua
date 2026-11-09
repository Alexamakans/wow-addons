-- Options window: Esc > Options > AddOns > Fishing (or /fish options).
-- The fishing key is set with /fish key.
local _, ns = ...

local function refresh() ns.Fishing:Refresh() end

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("enabled", "One-key fishing",
        "While a fishing pole is equipped and you're out of combat, the fishing key casts and reels in. "
        .. "Change the key with /fish key <key>.", refresh)
    o:Checkbox("lures", "Put on lures with the fishing key",
        "When the pole has no lure, the next press puts on the best lure in your bags that your skill allows.", refresh)
    o:Checkbox("autoLoot", "Loot catches automatically", "Take everything from the bobber without clicking.", refresh)
    o:Checkbox("splashBoost", "Splash boost",
        "While a pole is equipped: sound effects at full volume, music and ambience off, and distant sounds "
        .. "(such as other players' bobbers) muffled. Restored when the pole comes off.", refresh)
    o:Checkbox("debug", "Debug messages", "Print extra messages in chat.", refresh)
    o:End()
end)
