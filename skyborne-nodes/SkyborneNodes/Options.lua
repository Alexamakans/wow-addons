-- Options window: Esc > Options > AddOns > SkyborneNodes (or /skyborne options).
local _, ns = ...

local function pixels(v) return ("%d px"):format(v) end
local function yards(v) return ("%d yd"):format(v) end

ns.OnLoaded(function()
    local o = ns.Options
    local refresh = function() ns.Pins.Refresh() end
    o:Begin()
    o:Checkbox("enabled", "Learn and show nodes",
        "On Skyborne characters: learn leylines (Alliance) or elemental convergences "
        .. "(Horde) and pin them on the zone maps.", refresh)
    o:Checkbox("showUnconfirmed", "Show unconfirmed nodes",
        "Nodes only seen by hovering, not yet confirmed with your racial. "
        .. "Their pins are dimmed and may be off by a few dozen yards.", refresh)
    o:Slider("pinSize", "Pin size", "Size of the map pins.", 12, 40, 1, pixels, refresh)
    o:Slider("hoverRange", "Hover range (yd)",
        "How far away a node you hover can be. Used until five hovered nodes have been "
        .. "confirmed with your racial; after that the addon uses what it measured.",
        40, 150, 5, yards, function()
            ns.Store.Refresh(ns.data, ns.Learn.Range())
            ns.Pins.Refresh()
        end)
    o:End()
end)
