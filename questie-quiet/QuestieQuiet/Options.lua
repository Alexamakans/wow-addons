-- Options window: Esc > Options > AddOns > QuestieQuiet.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("enabled", "Hide Questie announcements",
        "Hides the \"Questie: ...\" messages that you and your group post to party, raid and instance chat.", ns.ApplyInstanceBubbles)
    o:Checkbox("instanceBubbles", "No bubbles in dungeons",
        "The game doesn't let addons hide single chat bubbles in dungeons and raids, so Questie's bubbles can't be picked out there. This turns party and raid chat bubbles off while you're in a dungeon or raid and back on when you leave. The chat lines are hidden either way.",
        ns.ApplyInstanceBubbles)
    o:End()
end)
