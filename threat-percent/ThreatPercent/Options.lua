-- Options window: Esc > Options > AddOns > ThreatPercent (or /tpc options).
local _, ns = ...

local function refresh() ns.Threat.UpdateAll() end

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("enabled", "Show threat on nameplates",
        "Your threat on each mob as a percentage next to its nameplate, in the game's threat colours.", refresh)
    o:Checkbox("onlyInGroup", "Only in a group", "Solo you're always at 100% on whatever attacks you.", refresh)
    o:Dropdown("side", "Side", { { "LEFT", "Left of the health bar" }, { "RIGHT", "Right of the health bar" } },
        "Which side of the health bar the percentage goes.", refresh)
    o:End()
end)
