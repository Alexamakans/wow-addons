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

-- "Draw from": which characters' items and recipes the queues may use. Each checkbox is
-- the account-wide value; its submenu overrides it for the logged-in character.
local OVERRIDE_TAG = { [true] = " (always)", [false] = " (never)" }

local function pickUsable()
    local list = {}
    if GlobalInventoryAPI and GlobalInventoryAPI.Characters then
        for _, c in ipairs(GlobalInventoryAPI.Characters() or {}) do list[#list + 1] = c end
    end
    local me = UnitGUID("player")
    local found = false
    for _, c in ipairs(list) do if c.guid == me then found = true end end
    if not found then list[#list + 1] = { guid = me, name = ns.PlayerFullName() or "?" } end
    local q = ns.queue
    MenuUtil.CreateContextMenu(nil, function(_, root)
        root:CreateTitle("Draw from")
        for _, c in ipairs(list) do
            local guid = c.guid
            local o = q:Override(me, guid)
            local label = (c.name or "?") .. (o == nil and "" or OVERRIDE_TAG[o])
            local box = root:CreateCheckbox(label, function() return q:IsUsable(guid) end, function()
                q:SetUsable(guid, not q:IsUsable(guid))
                ns.Refresh()
            end)
            -- Closing the whole menu shows the new label on reopening.
            local function radio(text, value)
                box:CreateRadio(text, function() return q:Override(me, guid) == value end, function()
                    q:SetOverride(me, guid, value)
                    ns.Refresh()
                    return MenuResponse and MenuResponse.CloseAll
                end)
            end
            radio(q:IsUsable(guid) and "Account (on)" or "Account (off)", nil)
            radio("Always", true)
            radio("Never", false)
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
    o:Button("Draw from", "Choose...", pickUsable,
        "Choose which characters' bags, bank and mail the craft queues may use, and which of them may be picked to craft reagents. Hover a name for a choice that applies only to the character you're logged in as: Always or Never instead of the account setting.")
    o:Button("Forget a character", "Forget...", pickCharacter,
        "Delete the recipes saved for one of your other characters, e.g. one you deleted.")
    o:End()
end)
