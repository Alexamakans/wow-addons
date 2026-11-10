-- Recipes: the account-wide recipe knowledge store. Pure Lua: touches no WoW globals.
local _, ns = ...

local Recipes = {}
ns.Recipes = Recipes
Recipes.__index = Recipes

local function addOutput(byOutput, itemID, recipeID)
    local list = byOutput[itemID]
    if not list then list = {}; byOutput[itemID] = list end
    for _, id in ipairs(list) do
        if id == recipeID then return end
    end
    list[#list + 1] = recipeID
end

function Recipes.New(data)
    data.version = 1
    data.craft = data.craft or {}
    data.chars = data.chars or {}
    data.recipes = data.recipes or {}
    data.known = data.known or {}
    local self = setmetatable({ data = data, byOutput = {} }, Recipes)
    for recipeID, recipe in pairs(data.recipes) do
        recipe.recipeID = recipeID
        if recipe.output then addOutput(self.byOutput, recipe.output, recipeID) end
    end
    return self
end

-- info.name is the full name (first + surname), shown as the crafter and used for sorting.
function Recipes:SetChar(guid, info)
    self.data.chars[guid] = { name = info.name, realm = info.realm, group = info.group }
end

-- info = { output, qmin, qmax, slots, skillLine }. Overwrites the recipe and marks guid as knowing it.
function Recipes:Record(guid, recipeID, info)
    local old = self.data.recipes[recipeID]
    if old and old.output and old.output ~= info.output then
        local list = self.byOutput[old.output] or {}
        for i = #list, 1, -1 do
            if list[i] == recipeID then table.remove(list, i) end
        end
    end
    self.data.recipes[recipeID] = {
        recipeID = recipeID, output = info.output, qmin = info.qmin, qmax = info.qmax,
        slots = info.slots, skillLine = info.skillLine,
    }
    self.data.known[recipeID] = self.data.known[recipeID] or {}
    self.data.known[recipeID][guid] = true
    if info.output then addOutput(self.byOutput, info.output, recipeID) end
end

-- Names (sorted) of characters in `group` who know the recipe, and whether myGuid is one.
local function knowers(self, recipeID, group, myGuid)
    local names, mine = {}, false
    for guid in pairs(self.data.known[recipeID] or {}) do
        local char = self.data.chars[guid]
        if guid == myGuid then mine = true end
        if char and char.group == group then names[#names + 1] = char.name or "?" end
    end
    table.sort(names)
    return names, mine
end

-- recipe|nil, mine, crafterName|nil. Prefers a recipe myGuid knows, then the lowest recipeID
-- known by any character in `group`. crafterName is only set when mine is false.
function Recipes:For(itemID, group, myGuid)
    local bestMine, bestAny, anyNames
    for _, recipeID in ipairs(self.byOutput[itemID] or {}) do
        local names, mine = knowers(self, recipeID, group, myGuid)
        if mine and (not bestMine or recipeID < bestMine) then bestMine = recipeID end
        if #names > 0 and (not bestAny or recipeID < bestAny) then bestAny, anyNames = recipeID, names end
    end
    if bestMine then return self.data.recipes[bestMine], true, nil end
    if bestAny then return self.data.recipes[bestAny], false, anyNames[1] end
    return nil, false, nil
end

function Recipes:IsCraft(itemID)
    return self.data.craft[itemID] == true
end

function Recipes:SetCraft(itemID, on)
    self.data.craft[itemID] = on and true or nil
end
