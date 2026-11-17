-- Follows flights: the route is read from the flight map when a destination is picked
-- (TakeTaxiNode), timing starts when the flight does, and each position sample goes to
-- the Tracker, whose finished legs are saved to the timings. A flight in progress is
-- saved at logout and picked up again after logging back in or /reload.
local _, ns = ...
local Flight = {}
ns.Flight = Flight

local TICK = 0.25        -- seconds between position samples
local TAKEOFF_WAIT = 5   -- seconds after picking a destination for the flight to start
local RESUME_WAIT = 5    -- seconds after logging in for UnitOnTaxi to say we're flying

local pending   -- { nodes, name, at }: a destination picked, not yet in the air
local flight    -- { tracker, ff, name, continent, startT }
local resuming  -- { flight, until }: a saved flight waiting for UnitOnTaxi
local ticker

-- The open flight map's nodes by slot, and the one we are at.
local function mapNodes()
    local mapID = GetTaxiMapID and GetTaxiMapID()
    if not mapID then return nil end
    local bySlot, current = {}, nil
    for _, node in ipairs(C_TaxiMap.GetAllTaxiNodes(mapID) or {}) do
        bySlot[node.slotIndex] = node
        if node.state == Enum.FlightPathState.Current then current = node end
    end
    return bySlot, current
end

-- The node IDs of the trip to a flight map slot, from here, with every stop on the
-- way, and the destination's name. Nil for where we are or an unreachable node: the
-- game gives a one-hop route to an undiscovered flight master next to us all the same.
function Flight.RouteTo(slot)
    local bySlot, current = mapNodes()
    if not bySlot or not current or not bySlot[slot] then return nil end
    if bySlot[slot].state == Enum.FlightPathState.Unreachable then return nil end
    local nodes = { current.nodeID }
    for hop = 1, GetNumRoutes(slot) or 0 do
        local stop = bySlot[TaxiGetNodeSlot(slot, hop, false)]
        if not stop then return nil end
        nodes[#nodes + 1] = stop.nodeID
    end
    if #nodes < 2 then return nil end
    return nodes, bySlot[slot].name
end

function Flight.Current()
    return flight
end

-- The player's position, or nil when the game gives none or we're on another continent.
local function position()
    local x, y, _, instance = UnitPosition("player")
    if not x or instance ~= flight.continent then return nil end
    return x, y
end

local function record(records)
    for _, r in ipairs(records) do ns.Timings.Record(ns.data, r.nodes, flight.ff, r.seconds, ns.Stamp()) end
end

local function updateBar(now)
    local eta, estimated = ns.Timings.Trip(ns.data, flight.tracker:Remaining(), flight.ff)
    local remaining = eta and eta - flight.tracker:Elapsed(now)
    ns.Bar:Set(remaining, now - flight.startT, estimated)
end

local function begin(f, now)
    flight = f
    ns.Bar:Show(f.name)
    updateBar(now)
end

-- The flight log's entry (FlightLog), written on landing; landed: at the last stop.
local function log(now, landed)
    local entry = flight.log
    if not entry then return end
    entry.seconds = now - flight.startT
    entry.landed = landed
    entry.resumed = flight.resumed or nil
    ns.FlightLog.Add(ns.data, entry)
end

local function finish()
    flight = nil
    ns.data.flight = nil
    ns.Bar:Hide()
end

local function tick()
    local now = GetTime()
    if pending and not flight then
        if UnitOnTaxi("player") then
            local last = ns.Nodes[pending.nodes[#pending.nodes]]
            local ff, stamp = ns.HasFrequentFlier(), ns.Stamp()
            begin({
                tracker = ns.Tracker.New(pending.nodes, ns.Nodes, now),
                ff = ff,
                name = pending.name,
                continent = last and last.c,
                startT = now,
                log = { guid = UnitGUID("player"), nodes = { unpack(pending.nodes) }, at = stamp.t, b = stamp.b,
                    copper = pending.copper, ff = ff },
            }, now)
            pending = nil
        elseif now - pending.at > TAKEOFF_WAIT then
            pending = nil -- no flight came of it (no money, closed the map…)
        end
    end
    if resuming then
        if UnitOnTaxi("player") then
            begin(resuming.flight, now)
            ns.data.flight = nil
            resuming = nil
        elseif now > resuming.untilT then
            -- Not flying after all (it ended while logged out): logged, untimed.
            local entry = resuming.flight.log
            if entry then
                entry.resumed, entry.landed = true, nil
                ns.FlightLog.Add(ns.data, entry)
            end
            ns.data.flight = nil
            resuming = nil
        end
    end
    if flight then
        if UnitOnTaxi("player") then
            record(flight.tracker:Sample(now, position()))
            updateBar(now)
        else
            local x, y = position()
            record(flight.tracker:Land(now, x, y))
            log(now, flight.tracker:AtEnd(x, y))
            finish()
        end
    end
    if not (pending or flight or resuming) and ticker then
        ticker:Cancel()
        ticker = nil
    end
end

local function watch()
    if not ticker then ticker = C_Timer.NewTicker(TICK, tick) end
end

hooksecurefunc("TakeTaxiNode", function(slot)
    if flight or not ns.data then return end
    local nodes, name = Flight.RouteTo(slot)
    if not nodes then return end
    local copper = TaxiNodeCost and TaxiNodeCost(slot)
    if type(copper) ~= "number" or ns.IsSecret(copper) then copper = nil end
    pending = { nodes = nodes, name = name, at = GetTime(), copper = copper }
    watch()
end)

-- The flight map shows which flight masters the character has discovered (Routes.
-- Discovered; the game's other sources call them all discovered): remember them, per
-- continent. Its routes are the game's own: remember them all (Routes). On the next
-- frame, once the map has its nodes.
ns.On("TAXIMAP_OPENED", function()
    C_Timer.After(0, function()
        if not ns.data then return end
        local bySlot, current = mapNodes()
        if not bySlot or not current then return end
        local list = {}
        for _, node in pairs(bySlot) do list[#list + 1] = node end
        local byContinent = {}
        for _, id in ipairs(ns.Routes.Discovered(list, Enum.FlightPathState.Unreachable)) do
            local pos = ns.Nodes[id]
            if pos then
                byContinent[pos.c] = byContinent[pos.c] or {}
                table.insert(byContinent[pos.c], id)
            end
        end
        local guid = UnitGUID("player")
        for continent, ids in pairs(byContinent) do ns.Routes.SetKnown(ns.data, guid, continent, ids) end
        local signature = ns.FlightMasters.Signature()
        local ff, stamp = ns.HasFrequentFlier(), ns.Stamp()
        -- The flight master's reaction to the player: their reputation standing with its
        -- faction (honored = 6, checked in game), which discounts prices.
        local reaction = UnitReaction and UnitReaction("npc", "player")
        if type(reaction) ~= "number" or ns.IsSecret(reaction) then reaction = nil end
        for slot in pairs(bySlot) do
            local nodes = Flight.RouteTo(slot)
            if nodes then
                -- The price the game shows, reputation and Frequent Flier included.
                local copper = TaxiNodeCost and TaxiNodeCost(slot)
                local cost = type(copper) == "number" and not ns.IsSecret(copper)
                    and { guid = guid, copper = copper, ff = ff, reaction = reaction } or nil
                ns.Routes.Save(ns.data, signature, nodes, cost, stamp)
            end
        end
    end)
end)

ns.On("PLAYER_LOGOUT", function()
    if not flight then return end
    local now = GetTime()
    local saved = flight.tracker:Save(now, time(), UnitGUID("player"))
    saved.ff, saved.name, saved.continent = flight.ff, flight.name, flight.continent
    saved.total = now - flight.startT
    saved.log = flight.log
    ns.data.flight = saved
end)

-- Resumed from the moment of entering the world: after a login the flight was paused
-- while offline; after a /reload it kept going (Tracker.Resume).
ns.On("PLAYER_ENTERING_WORLD", function(_, isReloadingUi)
    local saved = ns.data and ns.data.flight
    if not saved or flight then return end
    local now = GetTime()
    local tracker = ns.Tracker.Resume(saved, ns.Nodes, now, time(), isReloadingUi, UnitGUID("player"))
    if not tracker then -- another character's flight
        ns.data.flight = nil
        return
    end
    resuming = {
        flight = {
            tracker = tracker,
            ff = saved.ff,
            name = saved.name,
            continent = saved.continent,
            log = saved.log,
            resumed = true,
            -- Take-off: the segment's start, less the segments flown before it.
            startT = now - tracker:Elapsed(now) - ((saved.total or saved.elapsed) - saved.elapsed),
        },
        untilT = now + RESUME_WAIT,
    }
    watch()
end)
