-- Options window: Esc > Options > AddOns > Notes.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    ns.MinimapButton.Checkbox(o)
    o:Button("Notes window", "Open", function() ns.Window:Toggle() end,
        "Opens or closes the notes window, on the note you last had open. /notes does the same, and you can bind a key to it in Key Bindings > AddOns.")
    o:End()
end)
