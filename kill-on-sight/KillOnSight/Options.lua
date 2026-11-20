-- Options window: Esc > Options > AddOns > KillOnSight. Later tasks add more controls.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("glow", "Pulsing glow", "Pulse a glow around the nameplate of a kill-on-sight player.")
    o:Checkbox("sound", "Warning sound", "Play a warning sound when a kill-on-sight player shows up.")
    o:End()
end)
