-- Loot filters, pure Lua. Items sit in a tree like the auction house's categories:
--   equip                       Equippable
--   equip/c2/g<group>/s<sub>    Weapon > One-Handed > axe, sword... (groups as the AH's)
--   equip/c4/t<slot>/s<sub>     Armor > Head > Cloth, Leather...
--   equip/c4/t<slot>            Armor > Neck, Finger, Cloak... (no material level)
--   c<class>/s<sub>             everything else: Trade Goods > Cloth, Quest...
-- f.hidden[node] = true hides a node and all below it; false shows it again inside a
-- hidden parent. The deepest node with a rule decides. Unset means shown.
-- f.quality[q] = true hides an item quality, f.kinds[kind] = true a source kind,
-- f.money = true leaves money out of the values.
local _, ns = ...

local ItemFilter = {}
ns.ItemFilter = ItemFilter

local WEAPON, ARMOR = 2, 4
-- Armor slots that come in materials (cloth, leather...): these get a material level.
local MATERIAL_SLOTS = { [1] = true, [3] = true, [5] = true, [6] = true, [7] = true,
    [8] = true, [9] = true, [10] = true }
local ROBE, CHEST = 20, 5
-- Weapon subclass -> group, as Forever's AH (Blizzard_AuctionHouseUI/Camelot): 1 one-handed,
-- 2 two-handed, 3 ranged, 4 miscellaneous. scripts/gen-item-tree.py has the same groups.
local WEAPON_GROUP = { [0] = 1, [4] = 1, [7] = 1, [15] = 1, [13] = 1, [19] = 1,
    [1] = 2, [5] = 2, [8] = 2, [6] = 2, [10] = 2, [17] = 2,
    [2] = 3, [18] = 3, [3] = 3, [16] = 3, [20] = 4, [14] = 4 }
ItemFilter.WEAPON_GROUP = WEAPON_GROUP

local function weaponNode(sub)
    return "equip/c2/g" .. (WEAPON_GROUP[sub] or 4), "equip/c2/g" .. (WEAPON_GROUP[sub] or 4) .. "/s" .. sub
end

function ItemFilter.New(data)
    data.hidden = data.hidden or {}
    data.quality = data.quality or {}
    data.kinds = data.kinds or {}
    -- Weapon rules saved before the one-/two-handed level move under their group.
    local moved = {}
    for node, rule in pairs(data.hidden) do
        local sub = tonumber(node:match("^equip/c2/s(%d+)$"))
        if sub then moved[node] = rule end
    end
    for node, rule in pairs(moved) do
        data.hidden[node] = nil
        local _, leaf = weaponNode(tonumber(node:match("(%d+)$")))
        data.hidden[leaf] = rule
    end
    return data
end

-- The nodes from the top down to an item's leaf, from its class, subclass and inventory
-- type. nil when the class isn't known yet.
function ItemFilter.Path(classID, subclassID, invType)
    if not classID then return nil end
    subclassID = subclassID or 0
    if classID == WEAPON then
        local group, leaf = weaponNode(subclassID)
        return { "equip", "equip/c2", group, leaf }
    elseif classID == ARMOR then
        local slot = invType == ROBE and CHEST or (invType or 0)
        local t = "equip/c4/t" .. slot
        if MATERIAL_SLOTS[slot] then
            return { "equip", "equip/c4", t, t .. "/s" .. subclassID }
        end
        return { "equip", "equip/c4", t }
    end
    local c = "c" .. classID
    return { c, c .. "/s" .. subclassID }
end

-- The nodes from the top down to node itself: "equip/c4/t1" gives equip, equip/c4,
-- equip/c4/t1.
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
