-- Indexes over the generated recipe data. Pure Lua.
local _, ns = ...

local Data = {}
ns.Data = Data

local byProf, byName, byOutput

local function build()
    byProf, byName, byOutput = {}, {}, {}
    for id, r in pairs(ns.RecipeData) do
        r.id = id
        local list = byProf[r.p]
        if not list then list = {}; byProf[r.p] = list; byName[r.p] = {} end
        list[#list + 1] = r
        if r.o then
            byOutput[r.o] = byOutput[r.o] or {}
            table.insert(byOutput[r.o], r)
        end
        -- Some names appear twice (an old and a new version): keep the lower ID.
        local same = byName[r.p][r.n]
        if not same or same.id > id then byName[r.p][r.n] = r end
    end
    for _, list in pairs(byProf) do
        table.sort(list, function(a, b)
            if a.y ~= b.y then return a.y < b.y end
            return a.id < b.id
        end)
    end
end

-- A profession's recipes, by the skill they turn yellow at.
function Data.ForProf(skillLine)
    if not byProf then build() end
    return byProf[skillLine] or {}
end

local NONE = {}
-- The recipes that make an item.
function Data.ByOutput(itemID)
    if not byProf then build() end
    return byOutput[itemID] or NONE
end

-- A recipe as CraftPlanner's store keeps it (see its Recipes:Record), for queueing one
-- nobody has learned yet; nil for one that makes no item.
function Data.PlannerInfo(r)
    if not r.o then return nil end
    local slots = {}
    for i = 1, #(r.r or {}), 2 do slots[#slots + 1] = { itemIDs = { r.r[i] }, qty = r.r[i + 1] } end
    return { output = r.o, qmin = r.c, qmax = r.c, slots = slots, skillLine = r.p }
end

function Data.Get(spellID)
    if not byProf then build() end
    return ns.RecipeData[spellID]
end

function Data.ByName(skillLine, name)
    if not byProf then build() end
    return byName[skillLine] and byName[skillLine][name]
end
