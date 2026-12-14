-- Options window: Esc > Options > AddOns > RankCheck (or /rankcheck options).
local _, ns = ...

local function rescan() ns.Scanner:Schedule() end

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("marker", "Mark action buttons",
        "Show a bouncing red arrow on action buttons that hold a lower rank of a spell you know.", rescan)
    o:Checkbox("announce", "Chat messages",
        "Print a message when a lower-rank spell shows up on your action bars, for example after learning a new rank.",
        rescan)
    o:Button("Spell list", "Open",
        function() ns.filter:Open() end,
        "Choose which spells are checked: all except some, or only the ones you pick. Also /rankcheck spells.")
    o:End()
end)
