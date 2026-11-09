-- Options window: Esc > Options > AddOns > Gathering (or /gath options).
local _, ns = ...

local function seconds(v) return ("%d s"):format(v) end

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Header("Tracking")
    o:Checkbox("switching", "Switch tracking automatically",
        "Rotate between the tracking spells below. Only out of combat, never while casting, looting, dead or flying.")
    o:Slider("interval", "Seconds between switches", "How long each tracking spell stays on.", 2, 60, 1, seconds)
    o:Checkbox("onlyWhileMoving", "Only switch while moving", "Pause the rotation while you stand still.")
    o:Checkbox("trackHerbs", "Find Herbs", "Include Find Herbs in the rotation.")
    o:Checkbox("trackOre", "Find Minerals", "Include Find Minerals in the rotation.")
    o:Checkbox("trackTreasure", "Find Treasure", "Include Find Treasure (Dwarf racial) in the rotation.")
    o:Header("Other")
    o:Checkbox("debug", "Debug messages", "Print extra messages in chat.")
    o:End()
end)
