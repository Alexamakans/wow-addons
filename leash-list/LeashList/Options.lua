-- Options window: Esc > Options > AddOns > LeashList (or /leashlist options).
local _, ns = ...

function ns.Refresh()
    ns.List.Layout()
    ns.Track.Refresh()
end

ns.OnLoaded(function()
    local o = ns.Options
    local function whole(v) return ("%d"):format(v) end
    o:Begin()
    o:Checkbox("enabled", "Show the list",
        "The mobs chasing you and about how many seconds until each gives up. Move it in Edit Mode.", ns.Refresh)
    o:Slider("textSize", "Text size", "How big the names and numbers are.", 10, 24, 1, whole, ns.Refresh)
    o:Slider("maxRows", "Most mobs shown", "With more than this, the ones closest to giving up are left out.",
        3, 20, 1, whole, ns.Refresh)
    o:End()
end)
