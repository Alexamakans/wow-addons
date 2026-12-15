-- Options window: Esc > Options > AddOns > MailStash. The keep, always-send and
-- routing lists are edited from the preview panel; here each can be pruned.
local _, ns = ...

local function itemName(id)
    return ns.ItemName(id) or ("item " .. id) -- asked for, so the list shows it next time
end

local function routeLabel(r)
    local what
    if r.item then
        what = itemName(r.item)
    else
        local class = C_Item.GetItemClassInfo(r.class) or ("class " .. r.class)
        local sub = r.subclass and C_Item.GetItemSubClassInfo(r.class, r.subclass)
        what = "all " .. ((sub and sub ~= "") and (sub .. " (" .. class .. ")") or class)
    end
    return what .. " to " .. r.to
end

-- A menu of a list's entries; clicking one removes it.
local function pruneMenu(title, entries, remove)
    MenuUtil.CreateContextMenu(nil, function(_, root)
        root:CreateTitle(title .. " (click to remove)")
        if #entries == 0 then root:CreateTitle("Empty") end
        for _, e in ipairs(entries) do
            root:CreateButton(e.label, function()
                remove(e.key)
                ns.Run:Refresh()
            end)
        end
    end)
end

local function idEntries(set)
    local out = {}
    for id in pairs(set) do out[#out + 1] = { key = id, label = itemName(id) } end
    table.sort(out, function(a, b) return a.label < b.label end)
    return out
end

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()

    o:Header("Destination")
    -- Built each time the list opens, so a default set from ▾ or a newly seen character shows.
    local function choices()
        local out, seen = { { "", "(none)" } }, {}
        local function add(name)
            if name ~= "" and not seen[name] then
                seen[name] = true
                out[#out + 1] = { name, name }
            end
        end
        add(ns.settings.destination)
        for _, name in ipairs(ns.KnownCharacters()) do add(name) end
        table.sort(out, function(a, b)
            if (a[1] == "") ~= (b[1] == "") then return a[1] == "" end
            return ns.ByName(a[1], b[1])
        end)
        return out
    end
    o:Dropdown("destination", "Default destination", choices,
        "Where items go unless a routing rule says otherwise. Also settable from the arrow next to To:.",
        function() ns.Run:Refresh() end)
    o:Checkbox("autofill", "Auto-fill destination",
        "When the Send Mail tab opens with an empty To: box, put the default destination in it.")
    o:Checkbox("keepRecipient", "Keep last recipient",
        "After a mail goes out, put the name you just mailed back in the To: box, selected, so the next mail goes to them too or typing replaces it.")
    o:Checkbox("showPanel", "Show panel with Send Mail",
        "The list of what would be mailed, with the Mail items button, docked next to the mailbox. When off, open it from the arrow next to To:.")

    o:Header("Always keep")
    o:Checkbox("keepPotions", "Potions", nil, function() ns.Run:Refresh() end)
    o:Checkbox("keepElixirs", "Elixirs", nil, function() ns.Run:Refresh() end)
    o:Checkbox("keepFlasks", "Flasks", nil, function() ns.Run:Refresh() end)
    o:Checkbox("keepFood", "Food & drink", nil, function() ns.Run:Refresh() end)
    o:Checkbox("keepBandages", "Bandages", nil, function() ns.Run:Refresh() end)
    o:Checkbox("keepReagents", "Class reagents", nil, function() ns.Run:Refresh() end)
    o:Checkbox("keepAmmo", "Ammo", nil, function() ns.Run:Refresh() end)
    o:Checkbox("keepTools", "Profession tools", "Mining picks, skinning knives, hammers, spanners, enchanting rods and fishing poles.",
        function() ns.Run:Refresh() end)

    o:Checkbox("keepCamping", "Camping gear", "Flint and Tinder, Simple Wood, campfire kits, the camp tent and chair.",
        function() ns.Run:Refresh() end)
    o:Checkbox("keepJunk", "Junk (grey items)", "Poor-quality items, for selling to a vendor.",
        function() ns.Run:Refresh() end)
    o:Checkbox("keepGear", "Weapons and armor", "Unbound weapons and armor in your bags (bound ones are never mailed).",
        function() ns.Run:Refresh() end)

    o:Header("Lists")
    o:Button("Keep list", "Edit", function()
        pruneMenu("Keep list", idEntries(ns.data.keep), function(id) ns.data.keep[id] = nil end)
    end, "Items always kept. Add them by right-clicking an item in the stash panel.")
    o:Button("Always-send list", "Edit", function()
        pruneMenu("Always-send list", idEntries(ns.data.send), function(id) ns.data.send[id] = nil end)
    end, "Items sent even when a default category would keep them.")
    o:Button("Routing rules", "Edit", function()
        local entries = {}
        for _, r in ipairs(ns.data.routes) do entries[#entries + 1] = { key = r, label = routeLabel(r) } end
        pruneMenu("Routing rules", entries, ns.Lists.RemoveRoute)
    end, "Items or categories sent to someone other than the default destination.")

    o:Header("Sending")
    o:Checkbox("autoSend", "Send next mail by itself",
        "After you send the first mail, the rest go without a click. Only works if the game allows it.")
    o:End()
end)
