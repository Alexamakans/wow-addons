-- Options window: Esc > Options > AddOns > ZoneInfo (or /zoneinfo options).
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("enabled", "Show zone info on the world map",
        "Hovering a zone colours its name by faction and adds its level range.")
    o:Checkbox("showLevels", "Show level ranges",
        "The Group Finder's level range after the zone name, e.g. (1 - 14).")
    o:ColorSwatch("hordeColor", "Horde zones", "Red by default.")
    o:ColorSwatch("allianceColor", "Alliance zones", "Blue by default.")
    o:ColorSwatch("contestedColor", "Contested zones", "Yellow by default.")
    o:End()
end)
