-- Options window: Esc > Options > AddOns > ItemTags (or /itemtags options).
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    ns.MinimapButton.Checkbox(o)
    o:Checkbox("showBorders", "Show tag borders", "Draw a border in the tag's colour around tagged items in your bags.",
        function() if ns.Bags then ns.Bags:Refresh() end end)
    o:Checkbox("showTooltip", "Show tag tooltip line", "Add the item's tag to its tooltip, e.g. Tag: Vendor.")
    o:Dropdown("disenchantTag", "Disenchant tag", function()
        local choices = { { ns.Disenchant.AUTO, 'Automatic (a tag named "DE")' } }
        for _, t in ipairs(ns.Tags:List()) do choices[#choices + 1] = { t.id, t.name } end
        choices[#choices + 1] = { ns.Disenchant.NONE, "None" }
        return choices
    end, "The tag whose items the Disenchant macro and key disenchant, one per press: "
        .. "/click ItemTagsDisenchant, or Key Bindings > AddOns > Disenchant next tagged item.",
        function() ns.Disenchant.Update() end)
    o:Button("Tags", "Configure", function() if ns.Config then ns.Config:Open() end end,
        "Add, rename, recolour or delete tags.")
    o:End()
end)
