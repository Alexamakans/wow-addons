-- Options window: Esc > Options > AddOns > QuestSparkle (or /questsparkle options).
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("enabled", "Sparkle quest objects",
        "Sparkles around the object in front of you when you still need it for a quest. "
        .. "Turns on the game's soft-target interact, its nameplate and tooltip for objects; "
        .. "turning this off puts those settings back.", function() ns.Main.Refresh() end)
    o:End()
end)
