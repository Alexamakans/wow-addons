-- Options window: Esc > Options > AddOns > QuestMap (or /qm options).
-- The same settings are in the world map's filter menu.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("zoomedOut", "Quests on zoomed-out maps",
        "Show quest markers on the continent and world maps too, not only on zone maps. "
        .. "Also in the world map's filter menu.",
        function() ns.Map.SetZoomedOut(ns.settings.zoomedOut) end)
    o:Checkbox("enabled", "Only tracked quests on map",
        "Show world map quest markers only for the quests you track, the one you're following "
        .. "and the one selected in the quest log. Also in the world map's filter menu.",
        function() ns.Map.SetEnabled(ns.settings.enabled) end)
    o:End()
end)
