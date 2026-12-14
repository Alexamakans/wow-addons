-- The auction house's item categories, pure Lua: a copy of how Forever's own AH builds them
-- (Blizzard_AuctionHouseUI/Camelot/Blizzard_AuctionData.lua and Shared/Blizzard_AuctionData.lua),
-- same groups, same filters, same order. Keep it in step with that file.
--
-- A node: { id = "armor/s4/t1", label = {...}, filters = { {c, s, inv}, ... }, kids = {...} }.
-- A filter field left nil matches anything; a node matches an item if one of its own filters
-- or one of its kids does (the AH adds every filter to the parents too). An item files under
-- the deepest node that matches (the first of equals).
-- Labels: { "class", c } / { "sub", c, s } / { "slot", inv } name it from the client, as the AH
-- does; { "text", GLOBAL, "English" } is one of the AH's own strings.
-- Items the AH has no category for (keys, reagents, cosmetic armor...) go under an extra
-- "Other" root, by item class, so they can still be filtered.
local _, ns = ...

local AHTree = {}
ns.AHTree = AHTree

local WEAPON, ARMOR, CONTAINER, CONSUMABLE, QUIVER = 2, 4, 1, 0, 11
local TRADE_GOODS, PROJECTILE, RECIPE, QUEST, MISC = 7, 6, 9, 12, 15
local ENHANCEMENT, ENHANCEMENT_TEMP, BANDAGE = 6, 15, 7
local RECIPE_BOOK = 0
local CHEST, ROBE = 5, 20
-- Head, shoulder, chest, waist, legs, feet, wrist, hands, relic: each armor material's slots.
local ARMOR_SLOTS = { 1, 3, 5, 6, 7, 8, 9, 10, 28 }

local function text(global, english) return { "text", global, english } end

local Node = {}
Node.__index = Node

local function node(id, label)
    return setmetatable({ id = id, label = label, filters = {}, kids = {} }, Node)
end

function Node:Add(key, label)
    local kid = node(self.id .. "/" .. key, label)
    self.kids[#self.kids + 1] = kid
    return kid
end

function Node:Filter(c, s, inv)
    self.filters[#self.filters + 1] = { c, s, inv }
    return self
end

-- A kid named and filtered by class and subclass, like CreateSubCategoryAndFilter(c, s).
function Node:Sub(c, s, key)
    return self:Add(key or ("s" .. s), { "sub", c, s }):Filter(c, s)
end

local function filterMatches(f, c, s, inv)
    return (f[1] == nil or f[1] == c) and (f[2] == nil or f[2] == s)
        and (f[3] == nil or f[3] == inv)
end

function Node:Matches(c, s, inv)
    for _, f in ipairs(self.filters) do
        if filterMatches(f, c, s, inv) then return true end
    end
    for _, kid in ipairs(self.kids) do
        if kid:Matches(c, s, inv) then return true end
    end
    return false
end

-- The AH's sub-classes for a class: subclassesOf(c) when it gives some (the client's
-- C_AuctionHouse.GetAuctionItemSubClasses), else the fallback list.
local function subclasses(subclassesOf, fallback, c)
    local list = subclassesOf and subclassesOf(c)
    if type(list) == "table" and #list > 0 then return list end
    return fallback[c] or {}
end

-- Builds the tree. subclassesOf(c) gives the AH's sub-class list for a class (nil to use
-- only the fallback); kinds is the generated list of every { class, subclass, invType } in
-- the game (ns.ITEM_KINDS): it fills the fallback sub-class lists and the Other root.
function AHTree.Build(subclassesOf, kinds)
    kinds = kinds or {}
    local fallback, seen = {}, {}
    for _, k in ipairs(kinds) do
        local c, s = k[1], k[2]
        local key = c .. ":" .. s
        if not seen[key] then
            seen[key] = true
            fallback[c] = fallback[c] or {}
            table.insert(fallback[c], s)
        end
    end
    for _, list in pairs(fallback) do table.sort(list) end

    local roots = {}
    local function root(key, label)
        local n = node(key, label)
        roots[#roots + 1] = n
        return n
    end

    -- Weapons
    local weapons = root("weapons", text("AUCTION_CATEGORY_WEAPONS", "Weapons"))
    local one = weapons:Add("1h", text("AUCTION_SUBCATEGORY_ONE_HANDED", "One-Handed"))
    for _, s in ipairs({ 0, 4, 7, 15, 13, 19 }) do one:Sub(WEAPON, s) end
    local two = weapons:Add("2h", text("AUCTION_SUBCATEGORY_TWO_HANDED", "Two-Handed"))
    for _, s in ipairs({ 1, 5, 8, 6, 10 }) do two:Sub(WEAPON, s) end
    local ranged = weapons:Add("ranged", text("AUCTION_SUBCATEGORY_RANGED", "Ranged"))
    for _, s in ipairs({ 2, 18, 3, 16 }) do ranged:Sub(WEAPON, s) end
    local wmisc = weapons:Add("misc", text("AUCTION_SUBCATEGORY_MISCELLANEOUS", "Miscellaneous"))
    wmisc:Sub(WEAPON, 20)
    wmisc:Add("other", text("AUCTION_SUBCATEGORY_OTHER", "Other")):Filter(WEAPON, 14)

    -- Armor: each material by slot (robes count as chest), relics, then the rest.
    local armor = root("armor", text("AUCTION_CATEGORY_ARMOR", "Armor"))
    for _, mat in ipairs({ 4, 3, 2, 1 }) do
        local m = armor:Sub(ARMOR, mat)
        for _, inv in ipairs(ARMOR_SLOTS) do
            local slot = m:Add("t" .. inv, { "slot", inv }):Filter(ARMOR, mat, inv)
            if inv == CHEST then slot:Filter(ARMOR, mat, ROBE) end
        end
    end
    local relic = armor:Add("relic", text("AUCTION_SUBCATEGORY_RELIC", "Relic"))
    for _, s in ipairs({ 8, 7, 9 }) do relic:Sub(ARMOR, s) end
    local amisc = armor:Add("misc", { "sub", ARMOR, 0 })
    amisc:Add("t2", { "slot", 2 }):Filter(ARMOR, 0, 2)
    amisc:Add("cloak", text("AUCTION_SUBCATEGORY_CLOAK", "Cloak")):Filter(ARMOR, 1, 16)
    amisc:Add("t11", { "slot", 11 }):Filter(ARMOR, 0, 11)
    amisc:Add("t12", { "slot", 12 }):Filter(ARMOR, 0, 12)
    amisc:Add("t23", { "slot", 23 }):Filter(ARMOR, 0, 23)
    amisc:Sub(ARMOR, 6)
    amisc:Add("t4", { "slot", 4 }):Filter(ARMOR, 0, 4)

    -- Containers
    local containers = root("containers", text("AUCTION_CATEGORY_CONTAINERS", "Containers"))
    local function pairsUnder(parent, list)
        for _, p in ipairs(list) do parent:Sub(p[1], p[2], "c" .. p[1] .. "s" .. p[2]) end
    end
    pairsUnder(containers:Add("standard", text("AUCTION_SUBCATEGORY_STANDARD_CONTAINER", "Bags")),
        { { CONTAINER, 0 }, { CONTAINER, 1 } })
    pairsUnder(containers:Add("ammo", text("AUCTION_SUBCATEGORY_AMMO_CONTAINER", "Ammo Containers")),
        { { QUIVER, 2 }, { QUIVER, 3 } })
    pairsUnder(containers:Add("reagent", text("AUCTION_SUBCATEGORY_REAGENT_CONTAINER", "Reagent Bags")),
        { { CONTAINER, 2 }, { CONTAINER, 3 }, { CONTAINER, 4 }, { CONTAINER, 6 },
          { CONTAINER, 7 }, { CONTAINER, 9 }, { CONTAINER, 10 }, { CONTAINER, 11 } })

    -- Consumables: the AH's list minus item enhancements, which go in a group after bandages.
    local consumables = root("consumables", text("AUCTION_CATEGORY_CONSUMABLES", "Consumables"))
    for _, s in ipairs(subclasses(subclassesOf, fallback, CONSUMABLE)) do
        if s ~= ENHANCEMENT and s ~= ENHANCEMENT_TEMP then consumables:Sub(CONSUMABLE, s) end
        if s == BANDAGE then
            local enhance = consumables:Add("enhance",
                text("AUCTION_SUBCATEGORY_ITEM_ENHANCEMENT", "Item Enhancement"))
            enhance:Sub(CONSUMABLE, ENHANCEMENT)
            enhance:Sub(CONSUMABLE, ENHANCEMENT_TEMP)
        end
    end

    local tradeGoods = root("tradegoods", text("AUCTION_CATEGORY_TRADE_GOODS", "Trade Goods"))
    for _, s in ipairs(subclasses(subclassesOf, fallback, TRADE_GOODS)) do tradeGoods:Sub(TRADE_GOODS, s) end

    local projectile = root("projectile", text("AUCTION_CATEGORY_PROJECTILE", "Projectile"))
    for _, s in ipairs(subclasses(subclassesOf, fallback, PROJECTILE)) do projectile:Sub(PROJECTILE, s) end

    -- Recipes: the AH sorts books last.
    local recipes = root("recipes", text("AUCTION_CATEGORY_RECIPES", "Recipes"))
    local book
    for _, s in ipairs(subclasses(subclassesOf, fallback, RECIPE)) do
        if s == RECIPE_BOOK then book = true else recipes:Sub(RECIPE, s) end
    end
    if book then recipes:Sub(RECIPE, RECIPE_BOOK) end

    root("quest", text("AUCTION_CATEGORY_QUEST_ITEMS", "Quest Items")):Filter(QUEST)

    local misc = root("misc", text("AUCTION_CATEGORY_MISCELLANEOUS", "Miscellaneous")):Filter(MISC)
    for _, s in ipairs(subclasses(subclassesOf, fallback, MISC)) do misc:Sub(MISC, s) end

    local tree = setmetatable({ roots = roots }, { __index = AHTree })

    -- Other: every class with items the AH has no category for.
    local other = node("other", text("AUCTION_SUBCATEGORY_OTHER", "Other"))
    local classes = {}
    for _, k in ipairs(kinds) do
        if not tree:Find(k[1], k[2], k[3]) then classes[k[1]] = true end
    end
    local list = {}
    for c in pairs(classes) do list[#list + 1] = c end
    table.sort(list)
    for _, c in ipairs(list) do other:Add("c" .. c, { "class", c }) end
    roots[#roots + 1] = other
    tree.other = other
    return tree
end

-- The AH path of an item, root first, or nil when nothing matches. Where the AH lists an
-- item in two places (cloth cloaks are in Cloth and in Miscellaneous > Cloak), the most
-- specific one wins: the deepest; the first of equals.
function AHTree:Find(c, s, inv)
    local best
    local function walk(nodes, path)
        for _, n in ipairs(nodes) do
            if n.id ~= "other" and n:Matches(c, s, inv) then
                local here = { unpack(path) }
                here[#here + 1] = n.id
                if not best or #here > #best then best = here end
                walk(n.kids, here)
            end
        end
    end
    walk(self.roots, {})
    return best
end

-- The node path of an item from its class, subclass and inventory type: the AH's, or
-- Other > its class. nil when the class isn't known yet.
function AHTree:Path(c, s, inv)
    if not c then return nil end
    return self:Find(c, s or 0, inv or 0) or { "other", "other/c" .. c }
end

-- Every node id, top down in menu order.
function AHTree:Ids()
    local out = {}
    local function walk(nodes)
        for _, n in ipairs(nodes) do
            out[#out + 1] = n.id
            walk(n.kids)
        end
    end
    walk(self.roots)
    return out
end

-- The node with that id, for its label.
function AHTree:Node(id)
    local function walk(nodes)
        for _, n in ipairs(nodes) do
            if n.id == id then return n end
            local hit = walk(n.kids)
            if hit then return hit end
        end
    end
    return walk(self.roots)
end
