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

-- Records one recipe if learned. Marks in `seen` every recipeID it stands for (also when the
-- schematic isn't loaded yet, so a pruning pass won't forget it) and the skillLine in `lines`.
local function recordRecipe(guid, recipeID, seen, lines)
    local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
    if not (info and info.learned) then return end
    seen[recipeID] = true
    if _G.Professions and _G.Professions.GetHighestLearnedRecipe then
        info = _G.Professions.GetHighestLearnedRecipe(info) or info
    end
    seen[info.recipeID] = true
    local profession = C_TradeSkillUI.GetProfessionInfoByRecipeID(info.recipeID)
    local skillLine = profession and (profession.parentProfessionID or profession.professionID)
    if skillLine then lines[skillLine] = true end
    local schematic = C_TradeSkillUI.GetRecipeSchematic(info.recipeID, false)
    if not schematic then return end
    local slots = ns.RecipeSlots(schematic)
    -- An enchant makes no item, so it has no outputItemID; its reagents still count for
    -- queues. One with no slots yet is taken as not loaded.
    local enchant = Enum.TradeskillRecipeType and schematic.recipeType == Enum.TradeskillRecipeType.Enchant
    if not (schematic.outputItemID or (enchant and #slots > 0)) then return end
    ns.recipes:Record(guid, info.recipeID, {
        output = schematic.outputItemID,
        qmin = schematic.quantityMin,
        qmax = schematic.quantityMax,
        slots = slots,
        skillLine = skillLine,
    })
end

-- The open profession's skillLine, as recorded on its recipes.
local function openSkillLine()
    local base = C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
    return base and (base.parentProfessionID or base.professionID)
end

local run = 0

-- Records the open profession's learned recipes, PER_FRAME per frame. A newer call with
-- a trusted list supersedes a run still in progress. A run that reaches the end saw the
-- whole list, so recipes of that profession it didn't see are forgotten for this character.
function Capture.Now()
    if not (ns.recipes and inLocalMode()) then return end
    local guid = recordPlayer()
    if not guid then return end
    -- A filtered list is skipped without cancelling a full run still in progress.
    local ids = recipeIDs()
    if not ids then return end
    run = run + 1
    local mine, index = run, 1
    local seen, lines = {}, {}
    local open = openSkillLine()
    if open then lines[open] = true end
    local function step()
        if mine ~= run then return end
        local last = math.min(index + PER_FRAME - 1, #ids)
        for i = index, last do recordRecipe(guid, ids[i], seen, lines) end
        index = last + 1
        if index <= #ids then return C_Timer.After(0, step) end
        if #ids == 0 then return end -- an empty list is more likely not loaded than true
        for skillLine in pairs(lines) do ns.recipes:Prune(guid, skillLine, seen) end
        ns.Refresh()
    end
    step()
end

-- Drops knowledge of a profession this character had at the last check and no longer has.
-- Unlearning happens while logged in, so comparing with the last check catches it, and an
-- ID that doesn't match the recipes' skillLine prunes nothing. GetProfessions gives up to
-- 7 indexes (Forever's Camelot UI reads prim1, prim2, sec1..sec5); the 7th value of
-- GetProfessionInfo is the skillLine. Skipped while the skill data looks unloaded.
local function checkProfessions()
    if not (ns.recipes and GetProfessions and GetProfessionInfo) then return end
    local guid = recordPlayer()
    if not guid then return end
    local lines, any = {}, false
    local indexes = { GetProfessions() }
    for i = 1, select("#", GetProfessions()) do
        local index = indexes[i]
        local skillLine = index and select(7, GetProfessionInfo(index))
        if skillLine then lines[skillLine] = true; any = true end
    end
    local numSkills = C_SkillInfo and C_SkillInfo.GetNumSkillLines and C_SkillInfo.GetNumSkillLines()
    if not any and not (numSkills and numSkills > 0) then return end
    ns.recipes:SetSkillLines(guid, lines)
    ns.Refresh()
end

ns.OnLoaded(function()
    recordPlayer()
    C_Timer.After(10, checkProfessions)
end)
ns.On("SKILL_LINES_CHANGED", checkProfessions)
ns.On("TRADE_SKILL_LIST_UPDATE", Capture.Now)
ns.On("TRADE_SKILL_SHOW", Capture.Now)
