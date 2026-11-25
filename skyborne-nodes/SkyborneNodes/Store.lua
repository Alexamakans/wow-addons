-- The learned nodes, per faction, in SkyborneNodesData.
--   nodes[faction] = { { instance, obs = { {instance, x, y, kind, t}, ... }, px, py, confirmed }, ... }
--   samples = distances from a hover to the racial cast that later confirmed its node
-- Positions are world yards. A hover means "a node within the hover range of here",
-- a racial cast "a node within RACIAL_R of here". Pure logic: no game calls.
local _, ns = ...

local Store = {}
ns.Store = Store

local Geo = ns.Geo
local MAX_OBS = 20
local MAX_SAMPLES = 50
local MIN_SAMPLES = 5
local REPEAT_YARDS = 10 -- a hover this close to one the node already has adds nothing
local TOLERANCE = 2     -- circles may miss overlapping by this much (position jitter)
local MIN_RANGE, MAX_RANGE, RANGE_MARGIN = 40, 150, 10

function Store.Init(data)
    data.nodes = data.nodes or {}
    data.nodes.Horde = data.nodes.Horde or {}
    data.nodes.Alliance = data.nodes.Alliance or {}
    data.samples = data.samples or {}
    return data
end

function Store.Range(data, default)
    local s = data.samples
    if #s < MIN_SAMPLES then return default end
    local m = 0
    for _, v in ipairs(s) do if v > m then m = v end end
    return math.max(MIN_RANGE, math.min(MAX_RANGE, m + RANGE_MARGIN))
end

local function radius(o, range)
    return o.kind == "racial" and ns.C.RACIAL_R or range
end

function Store.Circles(node, range)
    local circles = {}
    for i, o in ipairs(node.obs) do circles[i] = { o.x, o.y, radius(o, range) } end
    return circles
end

local function pin(node, range)
    node.px, node.py = Geo.Best(Store.Circles(node, range))
end

-- Whether the observation could be this node: all their circles still overlap.
local function fits(node, obs, range)
    if node.instance ~= obs.instance then return false end
    local r = radius(obs, range)
    if Geo.Dist(node.px, node.py, obs.x, obs.y) > r + range + TOLERANCE then return false end
    local circles = Store.Circles(node, range)
    circles[#circles + 1] = { obs.x, obs.y, r }
    local _, _, slack = Geo.Best(circles)
    return slack >= -TOLERANCE
end

-- The node an observation belongs to, or nil for a new one. The only place that
-- decides this, so a node ID (the object's GUID, if it turns out readable) can
-- replace it.
function Store.Match(data, faction, obs, range)
    local best, bestConfirmed, bestDist
    for _, node in ipairs(data.nodes[faction] or {}) do
        if fits(node, obs, range) then
            local d = Geo.Dist(node.px, node.py, obs.x, obs.y)
            -- a hover prefers a node the racial confirmed
            local confirmed = obs.kind == "hover" and node.confirmed or false
            if not best or (confirmed and not bestConfirmed)
                or (confirmed == bestConfirmed and d < bestDist) then
                best, bestConfirmed, bestDist = node, confirmed, d
            end
        end
    end
    return best
end

-- Keeps at most MAX_OBS observations: the oldest hover goes first, racials last.
local function trim(node)
    while #node.obs > MAX_OBS do
        local drop = 1
        for i, o in ipairs(node.obs) do
            if o.kind == "hover" then drop = i; break end
        end
        table.remove(node.obs, drop)
    end
end

-- Adds an observation. Returns its node, and false when a repeated hover added nothing.
function Store.Add(data, faction, obs, range)
    local list = data.nodes[faction]
    local node = Store.Match(data, faction, obs, range)
    if not node then
        node = { instance = obs.instance, obs = {}, confirmed = false }
        list[#list + 1] = node
    elseif obs.kind == "hover" then
        for _, o in ipairs(node.obs) do
            if o.kind == "hover" and Geo.Dist(o.x, o.y, obs.x, obs.y) < REPEAT_YARDS then
                return node, false
            end
        end
    else
        for _, o in ipairs(node.obs) do
            if o.kind == "hover" then
                table.insert(data.samples, Geo.Dist(o.x, o.y, obs.x, obs.y))
            end
        end
        while #data.samples > MAX_SAMPLES do table.remove(data.samples, 1) end
    end
    node.obs[#node.obs + 1] = obs
    if obs.kind == "racial" then node.confirmed = true end
    trim(node)
    pin(node, range)
    return node, true
end

function Store.Refresh(data, range)
    for _, list in pairs(data.nodes) do
        for _, node in ipairs(list) do pin(node, range) end
    end
end

function Store.Forget(data, faction, node)
    local list = data.nodes[faction] or {}
    for i = #list, 1, -1 do
        if list[i] == node then table.remove(list, i) end
    end
end
