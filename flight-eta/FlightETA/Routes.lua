-- The routes the game reported at flight masters. Pure Lua.
--   data.routes[signature]["from>to"] = { from, stop…, to }
-- The game's route depends on which flight masters the character has discovered, so a
-- route is kept under that set (its signature) and only used under the same set.
--   data.known[guid][continent] = { nodeID… }: the flight masters a character has
-- discovered, from the flight map. The game's other sources call every flight master
-- discovered on Forever; the flight map lists them all too, but marks the undiscovered
-- ones unreachable (seen 2026-11-17: all 22 Horde Kalimdor stops listed, 11 reachable).
local _, ns = ...
local Routes = {}
ns.Routes = Routes

function Routes.Init(data)
    data.routes = data.routes or {}
    data.known = data.known or {}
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

-- Replaces a character's discovered flight masters on one continent.
function Routes.SetKnown(data, guid, continent, nodeIDs)
    local byContinent = data.known[guid]
    if not byContinent then
        byContinent = {}
        data.known[guid] = byContinent
    end
    local copy = {}
    for i, id in ipairs(nodeIDs) do copy[i] = id end
    byContinent[continent] = copy
end

-- A character's discovered flight masters on every continent, as a list.
function Routes.KnownList(data, guid)
    local list = {}
    for _, ids in pairs(data.known[guid] or {}) do
        for _, id in ipairs(ids) do list[#list + 1] = id end
    end
    return list
end

-- The same as a set: { [nodeID] = true }.
function Routes.Known(data, guid)
    local set = {}
    for _, id in ipairs(Routes.KnownList(data, guid)) do set[id] = true end
    return set
end

-- The discovered flight masters among the flight map's nodes ({ nodeID, state }): the
-- ones not marked unreachable, sorted. A discovered flight master cut off from every
-- other discovered one would be unreachable too; no route can go through it then.
function Routes.Discovered(mapNodes, unreachable)
    local ids = {}
    for _, node in ipairs(mapNodes) do
        if node.state ~= unreachable then ids[#ids + 1] = node.nodeID end
    end
    table.sort(ids)
    return ids
end
