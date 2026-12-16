-- Settings, the saved account-wide data and the profession list. Shared helpers, events
-- and settings loading are in Common.lua.
local _, ns = ...
ns.COLOR = "80c0ff"

ns.DEFAULTS = {
    showMinimap = true, -- the minimap button
    minimapAngle = 285, -- where it sits on the minimap's edge (degrees)
    useTrainer = true,        -- routes may use recipes a trainer teaches (known ones always)
    useItems = true,          -- and recipes taught by a recipe item with a known price
    recipeItems = true,       -- old settings, only read by migrations 2 and 3 (unknown keys are dropped on load)
    recipeSources = "items",
    minProfit = 0,            -- Make money: hide rows below this profit per craft (copper)
    onlyKnown = false,        -- Make money: only recipes this character knows
    aboveSkill = false,       -- Make money: also recipes this character's skill is too low to learn
    buySource = "listings",   -- reagents: a ns.Price.BUY_SOURCES value
    craftReagents = true,     -- a reagent this character can craft costs the cheaper of buying and crafting
    perCraft = 0,             -- routes: copper each craft counts as costing (more = fewer crafts)
    sellSource = "curLow",    -- crafted items: a ns.Price.SELL_SOURCES value
    vendorWhenHigher = true,  -- and the vendor price when it is more
    ahCut = true,             -- auction prices after the 5% cut
    countSales = true,        -- routes take what crafted items fetch off their cost (Make money always does)
    floodWarn = 25,           -- routes: warn when a step sells more than this % of what's listed (0 = off)
    migrated = 0,             -- settings migrations run (1: reagentSource curHigh -> listings (now in MigrateSettings), 2: recipeItems -> recipeSources, 3: recipeSources -> useTrainer/useItems,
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

-- The old price keys, on the raw saved table before unknown keys are dropped:
-- reagentSource -> buySource, saleSource -> sellSource, and sellCrafted ("best", "ah",
-- "vendor", "none") -> vendorWhenHigher / sellSource / countSales. An unknown value is
-- left out, so its default applies. Version 1 defaulted reagents to the current high;
-- those who never changed it (migration 1 not run yet) move to the listings.
function ns.MigrateSettings(saved)
    local Price = ns.Price
    if saved.reagentSource ~= nil then
        local source = saved.reagentSource
        if (tonumber(saved.migrated) or 0) < 1 and source == "curHigh" then source = "listings" end
        saved.buySource = Price.Valid(Price.BUY_SOURCES, source) and source or nil
        saved.reagentSource = nil
    end
    if saved.saleSource ~= nil then
        saved.sellSource = Price.Valid(Price.SELL_SOURCES, saved.saleSource) and saved.saleSource or nil
        saved.saleSource = nil
    end
    local sell = saved.sellCrafted
    if sell == "best" or sell == "none" then
        saved.vendorWhenHigher, saved.countSales = true, sell == "best"
    elseif sell == "ah" then
        saved.vendorWhenHigher, saved.countSales = false, true
    elseif sell == "vendor" then
        saved.sellSource, saved.countSales = "vendor", true
    end
    saved.sellCrafted = nil
end

ns.OnLoaded(function()
    if ns.settings.migrated < 1 then ns.settings.migrated = 1 end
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
