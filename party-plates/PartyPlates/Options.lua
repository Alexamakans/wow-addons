-- Options window: Esc > Options > AddOns > PartyPlates (or /pplates options).
local _, ns = ...

local function refresh() ns.Plates.UpdateAll() end
local function percent(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("border", "Border", "A bright border around party members' health bars.", refresh)
    o:ColorSwatch("borderColor", "Border colour", "The colour of the border around party members' health bars.", refresh)
    o:Checkbox("classColors", "Class-coloured health bars", "Colour party members' health bars by their class.", refresh)
    o:Checkbox("onTop", "Draw on top", "Party members' plates draw above everyone else's. "
        .. "Among themselves they keep the usual order.", refresh)
    o:Slider("scale", "Size",
        "How much bigger party members' plates are: a thicker health bar and a bigger name. 100% is normal size.",
        1, 3, 0.05, percent, refresh)
    o:End()
end)
