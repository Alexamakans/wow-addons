-- Capture: records the recipes this character knows into the recipe store whenever a
-- profession is opened locally. Linked, guild and NPC crafting lists are ignored.
local _, ns = ...

local Capture = {}
ns.Capture = Capture

local PER_FRAME = 50

local function inLocalMode()
    if _G.Professions and _G.Professions.InLocalCraftingMode then
        return _G.Professions.InLocalCraftingMode()
    end
    return not (C_TradeSkillUI.IsTradeSkillLinked() or C_TradeSkillUI.IsTradeSkillGuild()
        or C_TradeSkillUI.IsNPCCrafting())
end

local function recordPlayer()
    local guid = UnitGUID("player")
    if not (guid and ns.recipes) then return nil end
    ns.recipes:SetChar(guid, { name = ns.PlayerFullName(), realm = GetRealmName(), group = ns.Group() })
    return guid
end

-- Recipe IDs of the open profession, or nil when the list can't be trusted to be complete.
-- GetAllRecipeIDs is not in this client's API docs, so the fallback is GetFilteredRecipeIDs
-- (what Blizzard's own list uses), which only returns what the search text and filters
-- show. Then a run is skipped while any are active. Record is additive, so the book fills
-- in whenever the list is unfiltered.
local function recipeIDs()
    if C_TradeSkillUI.GetAllRecipeIDs then return C_TradeSkillUI.GetAllRecipeIDs() end
    if not C_TradeSkillUI.GetFilteredRecipeIDs then return nil end
    local text = C_TradeSkillUI.GetRecipeItemNameFilter and C_TradeSkillUI.GetRecipeItemNameFilter()
    if text and text ~= "" then return nil end
    local P = _G.Professions
    if not (P and P.IsUsingDefaultFilters and P.IsUsingDefaultFilters(true)) then return nil end
    return C_TradeSkillUI.GetFilteredRecipeIDs()
end

local function recordRecipe(guid, recipeID)
    local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
    if not (info and info.learned) then return end
    if _G.Professions and _G.Professions.GetHighestLearnedRecipe then
        info = _G.Professions.GetHighestLearnedRecipe(info) or info
    end
    local schematic = C_TradeSkillUI.GetRecipeSchematic(info.recipeID, false)
    if not (schematic and schematic.outputItemID) then return end
    local profession = C_TradeSkillUI.GetProfessionInfoByRecipeID(info.recipeID)
    ns.recipes:Record(guid, info.recipeID, {
        output = schematic.outputItemID,
        qmin = schematic.quantityMin,
        qmax = schematic.quantityMax,
        slots = ns.RecipeSlots(schematic),
        skillLine = profession and (profession.parentProfessionID or profession.professionID),
    })
end

local run = 0

-- Records the open profession's learned recipes, PER_FRAME per frame. A newer call with
-- a trusted list supersedes a run still in progress.
function Capture.Now()
    if not (ns.recipes and inLocalMode()) then return end
    local guid = recordPlayer()
    if not guid then return end
    -- A filtered list is skipped without cancelling a full run still in progress.
    local ids = recipeIDs()
    if not ids then return end
    run = run + 1
    local mine, index = run, 1
    local function step()
        if mine ~= run then return end
        local last = math.min(index + PER_FRAME - 1, #ids)
        for i = index, last do recordRecipe(guid, ids[i]) end
        index = last + 1
        if index <= #ids then C_Timer.After(0, step) end
    end
    step()
end

ns.OnLoaded(recordPlayer)
ns.On("TRADE_SKILL_LIST_UPDATE", Capture.Now)
ns.On("TRADE_SKILL_SHOW", Capture.Now)
