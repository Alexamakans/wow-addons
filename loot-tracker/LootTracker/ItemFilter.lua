-- Loot filters, pure Lua. Items sit in the auction house's category tree (AHTree.lua):
-- node ids such as "armor", "armor/s2" (Leather), "armor/s2/t1" (Leather > Head).
-- f.hidden[node] = true hides a node and all below it; false shows it again inside a
-- hidden parent. The deepest node with a rule decides. Unset means shown.
-- f.quality[q] = true hides an item quality, f.kinds[kind] = true a source kind,
-- f.money = true leaves money out of the values.
-- f.tree = 2 once rules are in the AH tree's ids (version 1 had an "Equippable" tree).
local _, ns = ...

local ItemFilter = {}
ns.ItemFilter = ItemFilter

local TREE_VERSION = 2

function ItemFilter.New(data)
    data.hidden = data.hidden or {}
    data.quality = data.quality or {}
    data.kinds = data.kinds or {}
    if next(data.hidden) == nil then data.tree = TREE_VERSION end
    return data
end

-- Version 1's path of an item, only to carry its saved rules over:
--   equip/c2/g<group>/s<sub> weapons (before that equip/c2/s<sub>), equip/c4/t<slot>[/s<sub>]
--   armor (material only on slots 1, 3, 5-10; robes as chest), c<class>/s<sub> the rest.
local V1_GROUP = { [0] = 1, [4] = 1, [7] = 1, [15] = 1, [13] = 1, [19] = 1,
    [1] = 2, [5] = 2, [8] = 2, [6] = 2, [10] = 2, [17] = 2,
    [2] = 3, [18] = 3, [3] = 3, [16] = 3, [20] = 4, [14] = 4 }
local V1_MATERIAL_SLOTS = { [1] = true, [3] = true, [5] = true, [6] = true, [7] = true,
    [8] = true, [9] = true, [10] = true }

local function v1Path(c, s, inv)
    if c == 2 then
        local g = "equip/c2/g" .. (V1_GROUP[s] or 4)
        return { "equip", "equip/c2", g, g .. "/s" .. s }
    elseif c == 4 then
        local slot = inv == 20 and 5 or inv
        local t = "equip/c4/t" .. slot
        if V1_MATERIAL_SLOTS[slot] then return { "equip", "equip/c4", t, t .. "/s" .. s } end
        return { "equip", "equip/c4", t }
    end
    return { "c" .. c, "c" .. c .. "/s" .. s }
end

-- Carries version 1 rules over to the AH tree: each kind of item (ns.ITEM_KINDS) stays
-- hidden or shown as it was. A node all of whose items were hidden gets hidden; a node with
-- some shown and some hidden is left shown.
function ItemFilter.Migrate(f, tree, kinds)
    if f.tree == TREE_VERSION then return end
    local old = { hidden = {} }
    for node, rule in pairs(f.hidden) do
        local sub = node:match("^equip/c2/s(%d+)$") -- before the hand groups
        if sub then
            node = "equip/c2/g" .. (V1_GROUP[tonumber(sub)] or 4) .. "/s" .. sub
        end
        old.hidden[node] = rule
    end
    -- hiddenAt[node] is true while every kind filed at or under node was hidden.
    local hiddenAt = {}
    for _, k in ipairs(kinds) do
        local was = v1Path(k[1], k[2], k[3])
        local hidden = not ItemFilter.Shows(old, was[#was])
        for _, node in ipairs(tree:Path(k[1], k[2], k[3])) do
            if hiddenAt[node] == nil then hiddenAt[node] = hidden
            else hiddenAt[node] = hiddenAt[node] and hidden end
        end
    end
    for k in pairs(f.hidden) do f.hidden[k] = nil end
    -- Top down: hide the highest nodes that were all hidden.
    local function walk(nodes)
        for _, n in ipairs(nodes) do
            if hiddenAt[n.id] then f.hidden[n.id] = true else walk(n.kids) end
        end
    end
    walk(tree.roots)
    f.tree = TREE_VERSION
end

-- The nodes from the top down to node itself: "armor/s1/t1" gives armor, armor/s1,
-- armor/s1/t1.
function ItemFilter.Ancestors(node)
    local out, at = {}, 0
    while true do
        local slash = node:find("/", at + 1, true)
        if not slash then break end
        out[#out + 1] = node:sub(1, slash - 1)
        at = slash
    end
    out[#out + 1] = node
    return out
end

-- The menu's tree from node lists, each top down (ns.ITEM_TREE, then paths of looted
-- items in case the game has a category the generated list lacks): roots and
-- kids[node] as ordered lists, first-seen order, no repeats.
function ItemFilter.Tree(...)
    local roots, kids, seen = {}, {}, {}
    local function add(node)
        if seen[node] then return end
        seen[node] = true
        local path = ItemFilter.Ancestors(node)
        if #path == 1 then
            roots[#roots + 1] = node
        else
            local parent = path[#path - 1]
            add(parent)
            kids[parent] = kids[parent] or {}
            table.insert(kids[parent], node)
        end
    end
    for i = 1, select("#", ...) do
        for _, node in ipairs((select(i, ...))) do add(node) end
    end
    return roots, kids
end

-- Whether a node shows: the deepest rule on its way down decides.
function ItemFilter.Shows(f, node)
    local path = ItemFilter.Ancestors(node)
    for i = #path, 1, -1 do
        local rule = f.hidden[path[i]]
        if rule ~= nil then return not rule end
    end
    return true
end

-- Whether some node below node is set apart from it (the menu marks it "partly").
function ItemFilter.Mixed(f, node)
    local prefix = node .. "/"
    local shows = ItemFilter.Shows(f, node)
    for n in pairs(f.hidden) do
        if n:sub(1, #prefix) == prefix and ItemFilter.Shows(f, n) ~= shows then return true end
    end
    return false
end

-- Shows or hides a node and everything below it.
function ItemFilter.Set(f, node, show)
    local prefix = node .. "/"
    for n in pairs(f.hidden) do
        if n:sub(1, #prefix) == prefix then f.hidden[n] = nil end
    end
    f.hidden[node] = nil
    if ItemFilter.Shows(f, node) ~= show then f.hidden[node] = not show end
end

function ItemFilter.Toggle(f, node)
    ItemFilter.Set(f, node, not ItemFilter.Shows(f, node))
end

-- Whether an item passes: info is { path = ItemFilter.Path(...) or nil, quality }.
-- Items whose class or quality isn't known yet pass.
function ItemFilter.ItemShows(f, info)
    if info.quality and f.quality[info.quality] then return false end
    if info.path and not ItemFilter.Shows(f, info.path[#info.path]) then return false end
    return true
end

-- The kind of a source key, for the source filter.
function ItemFilter.Kind(key)
    if key:match("^npc:%d+:%d+$") then return "spell" end
    return key:match("^(%a+)") or "unknown"
end

ItemFilter.KINDS = {
    { "npc", "Creatures" }, { "spell", "Skinning, gathering, Pick Pocket" },
    { "obj", "Objects: chests, herbs, ore" }, { "item", "Containers: clams, lockboxes" },
    { "fish", "Fishing" }, { "unknown", "Unknown" },
}

function ItemFilter.Active(f)
    return next(f.hidden) ~= nil or next(f.quality) ~= nil or next(f.kinds) ~= nil
        or f.money == true
end

function ItemFilter.Reset(f)
    for _, t in ipairs({ f.hidden, f.quality, f.kinds }) do
        for k in pairs(t) do t[k] = nil end
    end
    f.money = nil
end

-- The sources as filtered: hidden kinds go, each source keeps only the items that show
-- (infoOf(itemKey) gives { path, quality }), money goes if hidden. A source left with
-- nothing to show goes too. Loot counts stay, so drop chances stay true.
-- The input isn't changed.
function ItemFilter.Apply(f, sources, infoOf)
    if not ItemFilter.Active(f) then return sources end
    local out = {}
    for key, s in pairs(sources) do
        if not f.kinds[ItemFilter.Kind(key)] then
            local items, any = {}, false
            for itemKey, it in pairs(s.items) do
                if ItemFilter.ItemShows(f, infoOf(itemKey)) then
                    items[itemKey] = it
                    any = true
                end
            end
            local copper = f.money and 0 or s.copper
            if any or copper > 0 then
                out[key] = { loots = s.loots, copper = copper, first = s.first, last = s.last,
                    items = items }
            end
        end
    end
    return out
end
