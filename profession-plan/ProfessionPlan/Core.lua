-- Settings, the saved account-wide data and the profession list. Shared helpers, events
-- and settings loading are in Common.lua.
local _, ns = ...
ns.COLOR = "80c0ff"

ns.DEFAULTS = {
    useTrainer = true,        -- routes may use recipes a trainer teaches (known ones always)
    useItems = true,          -- and recipes taught by a recipe item with a known price
    recipeItems = true,       -- old settings, only read by migrations 2 and 3 (unknown keys are dropped on load)
    recipeSources = "items",
    minProfit = 0,            -- Make money: hide rows below this profit per craft (copper)
    onlyKnown = false,        -- Make money: only recipes this character knows
    aboveSkill = false,       -- Make money: also recipes this character's skill is too low to learn
    reagentSource = "listings", -- reagents: "listings" (what buying them costs now) or an AuctionValue source
    craftReagents = true,     -- a reagent this character can craft costs the cheaper of buying and crafting
    perCraft = 0,             -- routes: copper each craft counts as costing (more = fewer crafts)
    sellCrafted = "best",     -- routes count crafted items as sold: "best" of AH and vendor, "ah", "vendor", "none"
    saleSource = "curLow",    -- and for crafted items
    floodWarn = 25,           -- routes: warn when a step sells more than this % of what's listed (0 = off)
    migrated = 0,             -- settings migrations run (1: reagentSource curHigh -> listings, 2: recipeItems -> recipeSources, 3: recipeSources -> useTrainer/useItems,
                              -- 4: perCraft Off was 1, is 0)
    windowPoint = "CENTER",
    windowX = 0,
    windowY = 0,
}

-- The crafting professions, by skill line ID, in the order the dropdown shows them.
ns.PROFESSIONS = {
    { id = 171, name = "Alchemy" },
    { id = 164, name = "Blacksmithing" },
    { id = 185, name = "Cooking" },
    { id = 333, name = "Enchanting" },
    { id = 202, name = "Engineering" },
    { id = 129, name = "First Aid" },
    { id = 165, name = "Leatherworking" },
    { id = 197, name = "Tailoring" },
}
ns.MAX_SKILL = 300
-- Each cap needs the next rank from a trainer to go past it.
ns.RANKS = { { cap = 75, name = "Journeyman" }, { cap = 150, name = "Expert" }, { cap = 225, name = "Artisan" } }

-- Account-wide data:
--   trainer[spellID] = { s = skill needed, c = cost } from profession trainers
--   trainerMax[skillLine] = the highest skill requirement a trainer listed
--   ranks[skillLine][cap] = the cost of the rank that lifts that cap
--   known[guid] = { [spellID] = true } recipes each character knows
--   excluded[spellID] = true, recipes the user took out of routes
--   locked[guid][skillLine] = { from, to, route = Plan.Freeze(route) }, plans kept as they were
ns.OnLoaded(function()
    local d = ProfessionPlanData or {}
    d.trainer = d.trainer or {}
    d.trainerMax = d.trainerMax or {}
    d.ranks = d.ranks or {}
    d.known = d.known or {}
    d.excluded = d.excluded or {}
    d.locked = d.locked or {}
    ProfessionPlanData = d
    ns.data = d
end)

function ns.ProfessionName(skillLine)
    for _, p in ipairs(ns.PROFESSIONS) do
        if p.id == skillLine then return p.name end
    end
end

-- Version 1 defaulted reagents to the current high; buying from the listings is the
-- default now, and those who never changed it move with it.
ns.OnLoaded(function()
    if ns.settings.migrated < 1 then
        if ns.settings.reagentSource == "curHigh" then ns.settings.reagentSource = "listings" end
        ns.settings.migrated = 1
    end
    if ns.settings.migrated < 2 then
        if ns.settings.recipeItems == false then ns.settings.recipeSources = "trainer" end
        ns.settings.migrated = 2
    end
    if ns.settings.migrated < 3 then
        local s = ns.settings.recipeSources
        if s == "known" then ns.settings.useTrainer, ns.settings.useItems = false, false end
        if s == "trainer" then ns.settings.useItems = false end
        ns.settings.migrated = 3
    end
    if ns.settings.migrated < 4 then
        if ns.settings.perCraft == 1 then ns.settings.perCraft = 0 end
        ns.settings.migrated = 4
    end
end)
