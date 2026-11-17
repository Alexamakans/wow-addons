-- Splits a flight into timed legs from position samples. Pure Lua.
-- The trip's stops are known in order. Only the next stop is watched: the moment the
-- player is closest to it is where one leg ends and the next begins. A stop the path
-- never comes within MARGIN of isn't split at: its legs are timed together as a span.
-- The last stop is checked on landing.
local _, ns = ...
local Tracker = {}
Tracker.__index = Tracker
ns.Tracker = Tracker

local MARGIN = 100 -- yd: the closest approach must be this near the stop to split there
local PAST = 50    -- yd beyond the closest approach before the stop counts as passed

local function create(nodes, positions, segStart, nextIndex, startT)
    return setmetatable({
        nodes = nodes,
        positions = positions,
        segStart = segStart, -- index of the node the current segment started at
        next = nextIndex,    -- index of the stop being watched
        startT = startT,     -- when the current segment started
    }, Tracker)
end

function Tracker.New(nodes, positions, now)
    return create(nodes, positions, 1, 2, now)
end

local function slice(nodes, i, j)
    local out = {}
    for n = i, j do out[#out + 1] = nodes[n] end
    return out
end

local function dist2(p, x, y)
    local dx, dy = p.x - x, p.y - y
    return dx * dx + dy * dy
end

-- The time of the minimum of the parabola through three (t, d²) samples, clamped to
-- their range. Flying straight at a steady speed, d² is exactly a parabola in t.
local function vertex(a, b, c)
    if not a or not c then return b.t end
    local num = (b.t - a.t) ^ 2 * (b.d - c.d) - (b.t - c.t) ^ 2 * (b.d - a.d)
    local den = (b.t - a.t) * (b.d - c.d) - (b.t - c.t) * (b.d - a.d)
    if den == 0 then return b.t end
    local t = b.t - 0.5 * num / den
    return math.max(a.t, math.min(c.t, t))
end

-- Moves on to watch the following stop, splitting the segment at time t (or not).
function Tracker:advance(splitAt)
    local records = {}
    if splitAt then
        records[1] = { nodes = slice(self.nodes, self.segStart, self.next), seconds = splitAt - self.startT }
        self.segStart, self.startT = self.next, splitAt
    end
    self.next = self.next + 1
    self.min, self.last, self.startD = nil, nil, nil
    return records
end

-- A position sample at time now (x, y nil when the game gave none). Returns the legs
-- or spans this sample completed: { nodes = {…}, seconds = n }.
function Tracker:Sample(now, x, y)
    if x == nil or y == nil or self.next >= #self.nodes then return {} end
    local p = self.positions[self.nodes[self.next]]
    if not p then return self:advance(nil) end -- unknown stop: never split there
    local d2 = dist2(p, x, y)
    local s = { t = now, d = d2 }
    self.startD = self.startD or math.sqrt(d2)
    if not self.min or d2 < self.min.s.d then
        self.min = { s = s, before = self.last }
    elseif not self.min.after then
        self.min.after = s
    end
    self.last = s
    local minD = math.sqrt(self.min.s.d)
    if math.sqrt(d2) <= minD + PAST then return {} end
    if minD <= MARGIN then
        return self:advance(vertex(self.min.before, self.min.s, self.min.after))
    end
    -- Moving away without ever having come nearer than where the watch began (a
    -- take-off that loops away first) isn't passing the stop.
    if minD >= self.startD - PAST then return {} end
    return self:advance(nil)
end

-- Whether x, y is at the last stop (an early landing, a death or a teleport isn't).
function Tracker:AtEnd(x, y)
    local last = self.positions[self.nodes[#self.nodes]]
    return x ~= nil and y ~= nil and last ~= nil and dist2(last, x, y) <= MARGIN * MARGIN
end

-- On landing at time now: the last segment, only if the flight ended at the last stop.
function Tracker:Land(now, x, y)
    if not self:AtEnd(x, y) then return {} end
    return { { nodes = slice(self.nodes, self.segStart, #self.nodes), seconds = now - self.startT } }
end

-- The nodes still ahead, from where the current segment started.
function Tracker:Remaining()
    return slice(self.nodes, self.segStart, #self.nodes)
end

function Tracker:Elapsed(now)
    return now - self.startT
end

-- Plain data for the saved variables. now: GetTime(); epoch: time(); guid: the
-- character's, so no other character picks the flight up.
function Tracker:Save(now, epoch, guid)
    return { nodes = self.nodes, segStart = self.segStart, next = self.next,
        elapsed = now - self.startT, savedAt = epoch, savedAtT = now, guid = guid }
end

-- Continues a saved flight, or nil when another character saved it. After a login the
-- flight was paused while offline; after a /reload it kept going, so the time since
-- saving counts: by GetTime(), which runs on through a reload, else by time().
function Tracker.Resume(saved, positions, now, epoch, isReload, guid)
    if saved.guid ~= guid then return nil end
    local gap = 0
    if isReload then
        gap = (saved.savedAtT and now >= saved.savedAtT) and now - saved.savedAtT or epoch - saved.savedAt
    end
    return create(saved.nodes, positions, saved.segStart, saved.next, now - saved.elapsed - gap)
end
