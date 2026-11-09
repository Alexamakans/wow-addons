-- Options window: Esc > Options > AddOns > GlobalInventory. Also the "Forget a
-- character" button, which asks for confirmation before deleting saved data.
local _, ns = ...

local function forget(guid)
    ns.store:Forget(guid)
end

local function pickCharacter()
    MenuUtil.CreateContextMenu(nil, function(_, root)
        root:CreateTitle("Forget a character")
        local any
        for _, guid in ipairs(ns.store:AllCharacters()) do
            local rec = ns.store:Char(guid)
            if guid ~= ns.guid and rec then
                local label = (rec.name or "?") .. " — " .. (rec.realmName or "?") .. " (" .. (rec.faction or "?") .. ")"
                any = true
                root:CreateButton(label, function()
                    StaticPopup_Show("GLOBALINVENTORY_FORGET", label, nil, guid)
                end)
            end
        end
        if not any then root:CreateTitle("No other characters") end
    end)
end

local function refreshProfessions()
    ns.Professions.Refresh()
end

ns.OnLoaded(function()
    StaticPopupDialogs["GLOBALINVENTORY_FORGET"] = {
        text = "Forget everything GlobalInventory knows about %s?",
        button1 = YES,
        button2 = NO,
        OnAccept = function(_, guid) forget(guid) end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }

    local o = ns.Options
    o:Begin()
    o:Checkbox("showMinimap", "Show minimap button",
        "Show the GlobalInventory button on the minimap.", function() ns.Minimap:Refresh() end)
    o:Checkbox("tooltips", "Show counts in item tooltips",
        "Add a line to item tooltips with how many you own across your characters.")
    o:Checkbox("reagentExtra", "Show (+x) on profession reagents",
        "Next to a reagent, show how many more copies this group owns in this character's bank and mail and in other characters' bags, bank and mail. Equipped items are not counted.",
        refreshProfessions)
    o:Checkbox("recipeExtra", "Show (+x) in the recipe list",
        "Next to a recipe, show how many more crafts your group's stock allows than this character can make.",
        refreshProfessions)
    o:Button("Forget a character", "Forget...", pickCharacter,
        "Delete everything saved about one of your other characters.")
    o:End()
end)
