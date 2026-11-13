-- Options window: Esc > Options > AddOns > CraftPlanner. Also the "Forget a character"
-- button, which asks for confirmation before deleting what a character knows.
local _, ns = ...

local SOURCES = {
    { "curLow", "Current low" },
    { "curMed", "Current median" },
    { "curHigh", "Current high" },
    { "weekLow", "7-day low" },
    { "weekMed", "7-day median" },
    { "weekHigh", "7-day high" },
}

local function forget(guid)
    ns.recipes:ForgetChar(guid)
    ns.queue:ForgetChar(guid)
    ns.Refresh()
end

local function pickCharacter()
    local me = UnitGUID("player")
    local list = {}
    for guid, char in pairs(ns.recipes:Chars()) do
        if guid ~= me then
            list[#list + 1] = { guid = guid, label = (char.name or "?") .. " — " .. (char.realm or "?") }
        end
    end
    table.sort(list, function(a, b) return a.label:lower() < b.label:lower() end)
    MenuUtil.CreateContextMenu(nil, function(_, root)
        root:CreateTitle("Forget a character")
        for _, c in ipairs(list) do
            root:CreateButton(c.label, function()
                StaticPopup_Show("CRAFTPLANNER_FORGET", c.label, nil, c.guid)
            end)
        end
        if #list == 0 then root:CreateTitle("No other characters") end
    end)
end

-- Which characters' items the queues may use: a checkbox per character, this one too.
local function pickUsable()
    local list = {}
    if GlobalInventoryAPI and GlobalInventoryAPI.Characters then
        for _, c in ipairs(GlobalInventoryAPI.Characters() or {}) do list[#list + 1] = c end
    end
    local me = UnitGUID("player")
    local found = false
    for _, c in ipairs(list) do if c.guid == me then found = true end end
    if not found then list[#list + 1] = { guid = me, name = ns.PlayerFullName() or "?" } end
    MenuUtil.CreateContextMenu(nil, function(_, root)
        root:CreateTitle("Characters whose items are used")
        for _, c in ipairs(list) do
            root:CreateCheckbox(c.name or "?", function() return ns.queue:IsUsable(c.guid) end, function()
                ns.queue:SetUsable(c.guid, not ns.queue:IsUsable(c.guid))
                ns.Refresh()
            end)
        end
    end)
end

ns.OnLoaded(function()
    StaticPopupDialogs["CRAFTPLANNER_FORGET"] = {
        text = "Forget the recipes CraftPlanner knows for %s?",
        button1 = YES,
        button2 = NO,
        OnAccept = function(_, guid) forget(guid) end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
    -- Forgetting a character in GlobalInventory forgets it here too.
    if GlobalInventoryAPI and GlobalInventoryAPI.OnForget then GlobalInventoryAPI.OnForget(forget) end

    local o = ns.Options
    o:Begin()
    o:Checkbox("prices", "Show reagent prices and the craft tree",
        "Show prices on the profession window's reagent rows, with a buy/craft choice per reagent.", ns.Refresh)
    o:Checkbox("reagentExtra", "Show (+x) on profession reagents",
        "Next to a reagent, show how many more copies this group owns in this character's bank and mail and in other characters' bags, bank and mail. Equipped items are not counted.", ns.Refresh)
    o:Checkbox("recipeExtra", "Show (+x) in the recipe list",
        "Next to a recipe, show how many more crafts your group's stock allows than this character can make.", ns.Refresh)
    o:Dropdown("source", "Reagent price source", SOURCES,
        "Which auction price the reagents are bought at. High is the price three quarters of the listed quantity sells at or below.", ns.Refresh)
    o:Dropdown("outputSource", "Crafted item price source", SOURCES,
        "Which auction price the crafted item sells at, for its value and the profit. High is the price three quarters of the listed quantity sells at or below.", ns.Refresh)
    o:Dropdown("display", "Reagent display", { { "tree", "Tree" }, { "list", "Flat list" } },
        "Tree shows each crafted reagent's own reagents under it, folded until opened. Flat list shows only what you still need to buy, merged across every level.", ns.Refresh)
    o:Checkbox("tracker", "Show the craft queue tracker",
        "Show the craft queue's tracker on screen.", ns.Refresh)
    o:Button("Characters whose items are used", "Choose...", pickUsable,
        "Choose which characters' bags, bank and mail the craft queues may use.")
    o:Button("Forget a character", "Forget...", pickCharacter,
        "Delete the recipes saved for one of your other characters, e.g. one you deleted.")
    o:End()
end)
