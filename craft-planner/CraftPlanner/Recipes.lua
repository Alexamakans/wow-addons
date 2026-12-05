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
    data.open = data.open or {}
    local self = setmetatable({ data = data, byOutput = {} }, Recipes)
    for recipeID, recipe in pairs(data.recipes) do
        recipe.recipeID = recipeID
        if recipe.output then addOutput(self.byOutput, recipe.output, recipeID) end
    end
    return self
end

-- info.name is the full name (first + surname), shown as the crafter and used for sorting.
function Recipes:SetChar(guid, info)
    local old = self.data.chars[guid]
    self.data.chars[guid] = { name = info.name, realm = info.realm, group = info.group,
        skillLines = old and old.skillLines }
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

-- Stores a recipe nobody here has learned yet (info as in Record), so a queue can plan its
-- reagents. Recorded data wins: this never overwrites it, and marks no one as knowing it,
-- so For never offers it as a way to craft a reagent.
function Recipes:Remember(recipeID, info)
    if self.data.recipes[recipeID] then return end
    self.data.recipes[recipeID] = {
        recipeID = recipeID, output = info.output, qmin = info.qmin, qmax = info.qmax,
        slots = info.slots, skillLine = info.skillLine,
    }
    if info.output then addOutput(self.byOutput, info.output, recipeID) end
end

-- Removes guid from every recipe for which keep(recipe) is false; a recipe nobody knows any
-- more is dropped with its byOutput entry.
local function unlearn(self, guid, keep)
    for recipeID, who in pairs(self.data.known) do
        local recipe = self.data.recipes[recipeID]
        if who[guid] and not (recipe and keep(recipe)) then
            who[guid] = nil
            if next(who) == nil then
                self.data.known[recipeID] = nil
                self.data.recipes[recipeID] = nil
                local list = recipe and recipe.output and self.byOutput[recipe.output] or {}
                for i = #list, 1, -1 do
                    if list[i] == recipeID then table.remove(list, i) end
                end
            end
        end
    end
end

-- After a complete capture of one profession: guid no longer knows that profession's
-- recipes missing from `seen` (a set of recipeIDs).
function Recipes:Prune(guid, skillLine, seen)
    unlearn(self, guid, function(r) return r.skillLine ~= skillLine or seen[r.recipeID] end)
end

-- guid's professions are now `lines` (a set of skillLines). Knowledge of a profession that
-- was in guid's previous set and is gone now is dropped; the first call only remembers the set.
function Recipes:SetSkillLines(guid, lines)
    local char = self.data.chars[guid]
    if not char then return end
    local before = char.skillLines
    char.skillLines = lines
    if not before then return end
    local gone = {}
    for skillLine in pairs(before) do
        if not lines[skillLine] then gone[skillLine] = true end
    end
    if next(gone) == nil then return end
    unlearn(self, guid, function(r) return not gone[r.skillLine] end)
end

-- Forgets a character and everything it knows.
function Recipes:ForgetChar(guid)
    unlearn(self, guid, function() return false end)
    self.data.chars[guid] = nil
end

-- guid -> { name, realm, group } of every recorded character.
function Recipes:Chars()
    return self.data.chars
end

-- Characters (sorted by name) in `group` who know the recipe, as parallel lists of names and
-- guids, and whether myGuid is one. usable(guid) == false leaves a character out.
local function knowers(self, recipeID, group, myGuid, usable)
    local list, mine = {}, false
    for guid in pairs(self.data.known[recipeID] or {}) do
        local char = self.data.chars[guid]
        if guid == myGuid then mine = true end
        if char and char.group == group and not (usable and usable(guid) == false) then
            list[#list + 1] = { name = char.name or "?", guid = guid }
        end
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.guid < b.guid
    end)
    local names, guids = {}, {}
    for i, k in ipairs(list) do names[i], guids[i] = k.name, k.guid end
    return names, mine, guids
end

-- Full names of the characters in `group` who know recipeID, myGuid's first; nil if none.
function Recipes:Knowers(recipeID, group, myGuid)
    local names, mine = knowers(self, recipeID, group, myGuid)
    if mine then
        local me = self.data.chars[myGuid]
        local myName = me and me.name
        for i, name in ipairs(names) do
            if name == myName then table.remove(names, i); break end
        end
        table.insert(names, 1, myName or "?")
    end
    if #names == 0 then return nil end
    return names
end

-- recipe|nil, mine, crafterName|nil, crafterGuid|nil. Prefers a recipe myGuid knows, then the
-- lowest recipeID known by any character in `group`. crafterName is only set when mine is
-- false; crafterGuid is myGuid when mine. With usable, other characters for which
-- usable(guid) is false are never picked.
function Recipes:For(itemID, group, myGuid, usable)
    local bestMine, bestAny, anyNames, anyGuids
    for _, recipeID in ipairs(self.byOutput[itemID] or {}) do
        local names, mine, guids = knowers(self, recipeID, group, myGuid, usable)
        if mine and (not bestMine or recipeID < bestMine) then bestMine = recipeID end
        if #names > 0 and (not bestAny or recipeID < bestAny) then
            bestAny, anyNames, anyGuids = recipeID, names, guids
        end
    end
    if bestMine then return self.data.recipes[bestMine], true, nil, myGuid end
    if bestAny then return self.data.recipes[bestAny], false, anyNames[1], anyGuids[1] end
    return nil, false, nil, nil
end

function Recipes:IsCraft(itemID)
    return self.data.craft[itemID] == true
end

function Recipes:SetCraft(itemID, on)
    self.data.craft[itemID] = on and true or nil
end

-- Whether the crafted item's sub-tree is unfolded in the tree.
function Recipes:IsOpen(itemID)
    return self.data.open[itemID] == true
end

function Recipes:SetOpen(itemID, on)
    self.data.open[itemID] = on and true or nil
end
