-- Tree: the ordered display entries of the craft tree, with fold state. Pure Lua: touches no WoW globals.
local _, ns = ...

local Tree = {}
ns.Tree = Tree

local function arrowOf(node, isOpen)
    if node.mode ~= "craft" then return nil end
    return isOpen(node.itemID) and "open" or "closed"
end

-- Appends the children of an open crafted node as rows, recursively.
local function addChildren(entries, node, isOpen)
    for _, child in ipairs(node.children) do
        entries[#entries + 1] = { kind = "row", node = child, level = math.min(child.depth - 1, 2),
            extra = math.max(0, child.depth - 3), arrow = arrowOf(child, isOpen) }
        if child.mode == "craft" and isOpen(child.itemID) then addChildren(entries, child, isOpen) end
    end
end

-- slots: ordered { { slot, node|nil }, ... }; rest: nodes with no slot; isOpen(itemID) -> bool.
-- A closed crafted slot or rest node is followed by a summary of its children; an open one by them.
function Tree.Entries(slots, rest, isOpen)
    local entries = {}
    for _, s in ipairs(slots) do
        local node = s.node
        entries[#entries + 1] = { kind = "slot", slot = s.slot, node = node, arrow = node and arrowOf(node, isOpen) }
        if node and node.mode == "craft" then
            if isOpen(node.itemID) then
                addChildren(entries, node, isOpen)
            else
                entries[#entries + 1] = { kind = "summary", node = node, count = #node.children, level = 1 }
            end
        end
    end
    for _, node in ipairs(rest) do
        entries[#entries + 1] = { kind = "row", node = node, level = math.min(node.depth - 1, 2),
            extra = math.max(0, node.depth - 3), arrow = arrowOf(node, isOpen) }
        if node.mode == "craft" then
            if isOpen(node.itemID) then
                addChildren(entries, node, isOpen)
            else
                entries[#entries + 1] = { kind = "summary", node = node, count = #node.children,
                    level = math.min(node.depth, 2) }
            end
        end
    end
    return entries
end

-- Unique itemIDs of every crafted node in the plan, depth first.
function Tree.Crafted(plan)
    local ids, seen = {}, {}
    local function visit(nodes)
        for _, node in ipairs(nodes) do
            if node.mode == "craft" then
                if not seen[node.itemID] then seen[node.itemID] = true; ids[#ids + 1] = node.itemID end
                visit(node.children)
            end
        end
    end
    visit(plan.rows)
    return ids
end

-- nil when nothing is crafted, "unfold" when any crafted node is closed, else "fold".
function Tree.FoldState(plan, isOpen)
    local ids = Tree.Crafted(plan)
    if #ids == 0 then return nil end
    for _, id in ipairs(ids) do
        if not isOpen(id) then return "unfold" end
    end
    return "fold"
end
