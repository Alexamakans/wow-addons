-- Settings and saved CVar state. Shared helpers, events and settings loading
-- are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    enabled = true, -- sparkle quest objects and keep the soft-target CVars on
    debug = false,
}

ns.OnLoaded(function()
    -- Not settings: the original values of the CVars this addon changes, kept
    -- in saved variables so they can be restored after a /reload.
    QuestSparkleState = QuestSparkleState or {}
    QuestSparkleState.cvars = QuestSparkleState.cvars or {}
    ns.state = QuestSparkleState
end)
