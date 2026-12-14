-- Options window: Esc > Options > AddOns > BuffGlow (or /bfg options).
local _, ns = ...

local function update() ns.Glow.Update() end

local function duration(v)
    if v == 0 then return "only when gone" end
    return v % 60 == 0 and ("%d min"):format(v / 60) or ("%d:%02d"):format(math.floor(v / 60), v % 60)
end

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("enabled", "Glow for missing buffs",
        "Out of combat, action buttons glow when the buff they cast is missing or running out. "
        .. "Hover a button and press Ctrl+Alt+Shift to stop it glowing for that buff.", update)
    o:Slider("expiringSeconds", "Glow when running out",
        "Start glowing when a buff has this long left. At 0 a button only glows once the buff is gone.",
        0, 600, 15, duration, update)
    o:Button("Buff list", "Open",
        function() ns.filter:Open() end,
        "Choose which watched buffs glow, or switch to glowing only for the buffs you pick. Also /bfg list.")
    o:End()
end)
