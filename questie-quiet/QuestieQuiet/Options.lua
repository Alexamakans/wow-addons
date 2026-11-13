-- Options window: Esc > Options > AddOns > QuestieQuiet.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("enabled", "Hide Questie announcements",
        "Hides the \"Questie: ...\" messages that you and your group post to party, raid and instance chat.")
    o:End()
end)
