-- The routes the game reported at flight masters. Pure Lua.
--   data.routes[signature]["from>to"] = { from, stop…, to }
-- The game's route depends on which flight masters the character has discovered, so a
-- route is kept under that set (its signature) and only used under the same set.
local _, ns = ...
local Routes = {}
ns.Routes = Routes

function Routes.Init(data)
    data.routes = data.routes or {}
    return data
end

-- The signature of a set of discovered node IDs: sorted, without repeats.
function Routes.Signature(nodeIDs)
    local seen, list = {}, {}
    for _, id in ipairs(nodeIDs) do
        if not seen[id] then
            seen[id] = true
            list[#list + 1] = id
        end
    end
    table.sort(list)
    return table.concat(list, ",")
end

function Routes.Save(data, signature, nodes)
    local set = data.routes[signature]
    if not set then
        set = {}
        data.routes[signature] = set
    end
    local copy = {}
    for i, id in ipairs(nodes) do copy[i] = id end
    set[nodes[1] .. ">" .. nodes[#nodes]] = copy
end

function Routes.Get(data, signature, from, to)
    local set = data.routes[signature]
    return set and set[from .. ">" .. to] or nil
end
