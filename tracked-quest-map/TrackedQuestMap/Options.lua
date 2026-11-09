-- Options window: Esc > Options > AddOns > TrackedQuestMap (or /tqm options).
-- The same setting is in the world map's filter menu.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("enabled", "Only show tracked quests on the world map",
        "Show world map quest markers only for the quests you track, the one you're following "
        .. "and the one selected in the quest log. Also in the world map's filter menu.",
        function() ns.Map.SetEnabled(ns.settings.enabled) end)
    o:End()
end)
