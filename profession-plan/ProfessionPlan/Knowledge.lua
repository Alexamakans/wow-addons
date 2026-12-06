-- What the game tells us as we play: the recipes each character knows (read from the
-- profession window), what profession trainers teach and ask for, and current skill.
-- Also turns that into what a route may use (Knowledge.Info).
local _, ns = ...

local Knowledge = {}
ns.Knowledge = Knowledge

local listeners = {}
function Knowledge.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed()
    for _, fn in ipairs(listeners) do fn() end
end

local function guid() return UnitGUID("player") end

-- Current skill ----------------------------------------------------------------------

-- rank, maxRank of the character's profession with this skill line; nil without it.
function Knowledge.Skill(skillLine)
    if not GetProfessions then return nil end
    for _, index in pairs({ GetProfessions() }) do
        local _, _, rank, maxRank, _, _, line = GetProfessionInfo(index)
        if line == skillLine then return rank, maxRank end
    end
end

-- The character's crafting professions, in ns.PROFESSIONS order.
function Knowledge.MyProfessions()
    local list = {}
    for _, p in ipairs(ns.PROFESSIONS) do
        if Knowledge.Skill(p.id) then list[#list + 1] = p.id end
    end
    return list
end

-- Known recipes -----------------------------------------------------------------------

-- Known by this character: recorded from its profession window here or by CraftPlanner
-- (which lists this character first).
function Knowledge.Known(recipe)
    local mine = ns.data and ns.data.known[guid()]
    if mine and mine[recipe.id] then return true end
    local names = CraftPlannerAPI and CraftPlannerAPI.Knows and CraftPlannerAPI.Knows(recipe.id)
    if names and ns.SameName(names[1], ns.PlayerFullName()) then return true end
    return IsPlayerSpell ~= nil and IsPlayerSpell(recipe.id) or false
end

-- Other characters who know it (full names), through CraftPlanner; nil if none.
function Knowledge.Alts(recipe)
    local names = CraftPlannerAPI and CraftPlannerAPI.Knows and CraftPlannerAPI.Knows(recipe.id)
    if not names then return nil end
    local me = ns.PlayerFullName()
    local others = {}
    for _, n in ipairs(names) do
        if not ns.SameName(n, me) then others[#others + 1] = n end
    end
    return #others > 0 and others or nil
end

local function ownWindow()
    return not (C_TradeSkillUI.IsTradeSkillLinked() or C_TradeSkillUI.IsTradeSkillGuild()
        or C_TradeSkillUI.IsNPCCrafting())
end

local capturePending = false
local function captureKnown()
    capturePending = false
    if not (ns.data and C_TradeSkillUI) or not ownWindow() then return end
    -- GetAllRecipeIDs may not exist; the filtered list then gives what the window shows
    -- (only the IDs returned are updated, so a search narrows the update, nothing more).
    local ids = (C_TradeSkillUI.GetAllRecipeIDs and C_TradeSkillUI.GetAllRecipeIDs())
        or (C_TradeSkillUI.GetFilteredRecipeIDs and C_TradeSkillUI.GetFilteredRecipeIDs())
    if not ids then return end
    local mine = ns.data.known[guid()] or {}
    ns.data.known[guid()] = mine
    local any = false
    for _, id in ipairs(ids) do
        local info = C_TradeSkillUI.GetRecipeInfo(id)
        if info then
            local learned = info.learned and true or nil
            if mine[id] ~= learned then mine[id] = learned; any = true end
        end
    end
    if any then changed() end
end

local function queueCapture()
    if capturePending then return end
    capturePending = true
    C_Timer.After(0.5, captureKnown)
end
ns.On("TRADE_SKILL_SHOW", queueCapture)
ns.On("TRADE_SKILL_LIST_UPDATE", queueCapture)
ns.On("NEW_RECIPE_LEARNED", queueCapture)
ns.On("SKILL_LINES_CHANGED", function() changed() end)

-- Profession trainers -------------------------------------------------------------------

local FILTERS = { "available", "unavailable", "used" }

local function lineByName(name)
    for _, p in ipairs(ns.PROFESSIONS) do
        if p.name == name then return p.id end
    end
end

local function rankCap(name)
    for _, r in ipairs(ns.RANKS) do
        if r.name == name then return r.cap end
    end
end

-- Reads every service the open profession trainer lists, with all filters on.
local function readTrainer()
    if not (IsTradeskillTrainer and IsTradeskillTrainer()) or not ns.data then return end
    local restore = {}
    for _, f in ipairs(FILTERS) do
        if not GetTrainerServiceTypeFilter(f) then
            restore[#restore + 1] = f
            SetTrainerServiceTypeFilter(f, true)
        end
    end
    local d, any = ns.data, false
    for i = 1, GetNumTrainerServices() do
        local name, kind, _, _, subText = GetTrainerServiceInfo(i)
        if name and not ns.IsSecret(name) and kind ~= "header" then
            local skillName, req = GetTrainerServiceSkillReq(i)
            local line = lineByName(skillName)
                or lineByName(GetTrainerServiceSkillLine and GetTrainerServiceSkillLine(i))
            local cost = GetTrainerServiceCost(i) or 0
            -- A rank: "Tailoring" with the subtext "Journeyman", or "Journeyman Tailoring".
            local rankName, profName = name:match("^(%a+) (.+)$")
            local cap = rankCap(subText) or (rankName and lineByName(profName) and rankCap(rankName))
            line = line or lineByName(name) or (profName and lineByName(profName))
            if cap and line then
                d.ranks[line] = d.ranks[line] or {}
                d.ranks[line][cap] = cost
                any = true
            elseif line then
                local recipe = ns.Data.ByName(line, name)
                if recipe then
                    d.trainer[recipe.id] = { s = req or 1, c = cost }
                    if req and req > (d.trainerMax[line] or 0) then d.trainerMax[line] = req end
                    any = true
                end
            end
        end
    end
    for _, f in ipairs(restore) do SetTrainerServiceTypeFilter(f, false) end
    if any then changed() end
end

ns.On("TRAINER_SHOW", function() C_Timer.After(0.3, readTrainer) end)

function Knowledge.RankCost(skillLine, cap)
    local r = ns.data and ns.data.ranks[skillLine]
    return r and r[cap]
end

-- What routes may use ---------------------------------------------------------------------

function Knowledge.Excluded(recipe) return ns.data and ns.data.excluded[recipe.id] or false end

function Knowledge.SetExcluded(recipe, on)
    ns.data.excluded[recipe.id] = on or nil
    changed()
end

-- How the character would get a recipe it doesn't know: cost (nil if unknown), how
-- ("train" or "item"), learn skill, whether that skill is estimated, and whether a route
-- may use it (allowItems: the Recipe items option).
function Knowledge.Learn(recipe, allowItems)
    local t = ns.data and ns.data.trainer[recipe.id]
    if t then return t.c, "train", t.s, false, true end
    if recipe.i then
        local cost, where = ns.Prices.RecipeItem(recipe.i)
        local learn, est = ns.Skill.LearnSkill(recipe)
        return cost, "item", learn, est, allowItems and cost ~= nil, where
    end
    local learn, est = ns.Skill.LearnSkill(recipe)
    -- Trainers of this profession were read and didn't list it, though it is in the
    -- skill range they cover: Forever doesn't teach it.
    local max = ns.data and ns.data.trainerMax[recipe.p]
    local offered = not (max and learn <= max)
    return nil, "train", learn, est, offered
end

-- The planner's info(recipe): nil when the route may not use it. sources: the Recipes
-- setting, "known", "trainer" (also recipes to learn from a trainer) or "items" (also
-- recipe items).
function Knowledge.Info(recipe, sources)
    if Knowledge.Excluded(recipe) then return nil end
    if Knowledge.Known(recipe) then return { known = true, learn = 1 } end
    if sources == "known" then return nil end
    local cost, how, learn, est, usable, where = Knowledge.Learn(recipe, sources == "items")
    if not usable then return nil end
    return { known = false, cost = cost, how = how, learn = learn, estimated = est, where = where }
end
