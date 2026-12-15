-- Settings. Shared helpers, events and settings loading are in Common.lua.
-- The addon shows as "QuestMap" but keeps the folder and saved-variable name
-- TrackedQuestMap, so players' settings carry over and no second copy installs.
local _, ns = ...

ns.DEFAULTS = {
    enabled = true,   -- world map quest markers only for tracked quests
    zoomedOut = true, -- quest markers on continent and world maps too
}

ns.TITLE = "QuestMap"
