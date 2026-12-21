-- Options window: Esc > Options > AddOns > KillOnSight (or /kos options).
local _, ns = ...

local function refresh() ns.KosPlates.UpdateAll() end
local function percent(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end
local function seconds(v) return ("%d s"):format(v) end

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    ns.MinimapButton.Checkbox(o)
    o:Header("Nameplate")
    o:ColorSwatch("borderColor", "Border colour", "The colour of the border around a kill-on-sight player's nameplate.", refresh)
    o:Checkbox("glow", "Pulsing glow", "Pulse a glow around the nameplate of a kill-on-sight player.", refresh)
    o:Slider("scale", "Size", "How much bigger a kill-on-sight player's nameplate is. 100% is normal size.",
        1, 2, 0.05, percent, refresh)
    o:Header("Alert")
    o:Checkbox("sound", "Warning sound", "Play a warning sound when a kill-on-sight player shows up.")
    o:Checkbox("popup", "Warning text", "Show the player's name, who tagged them and why in big text mid-screen, like a raid warning, when they show up.")
    o:Slider("soundCooldown", "Alert cooldown", "The least time between two alerts for the same player.",
        10, 300, 5, seconds)
    o:End()
end)
