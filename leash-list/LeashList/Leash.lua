-- Estimated leash timers. The game exposes none, so this is what players measured in
-- Classic: a mob gives up a fixed time, by its level, after the last thing that extends
-- its leash. No game calls here; Track.lua feeds it.
local _, ns = ...
local Leash = {}
ns.Leash = Leash
Leash.__index = Leash

local PHYSICAL = 1
local PACK_WINDOW = 1  -- mobs joining within this many seconds of each other are one pack
local CAST_WINDOW = 2.5 -- spell damage later than this after a cast is a damage-over-time tick

local DURATIONS = { { 50, 15 }, { 45, 14 }, { 40, 13 }, { 30, 12 }, { 1, 11 } } -- from level, seconds
local LONGEST = 15

-- Unknown levels (nil, or -1 for a skull) get the longest.
function Leash.Duration(level)
    for _, d in ipairs(DURATIONS) do
        if level and level >= d[1] then return d[2] end
    end
    return LONGEST
end

local LANDED = { WOUND = true, RESIST = true, IMMUNE = true, ABSORB = true, BLOCK = true }

-- Whether a UNIT_COMBAT action on a mob extends its leash. sinceCast: seconds since your
-- or your pet's last harmful cast, nil if none.
function Leash.Restarts(action, school, sinceCast)
    if not LANDED[action] then return false end
    if action == "WOUND" and school ~= PHYSICAL then
        return sinceCast ~= nil and sinceCast <= CAST_WINDOW
    end
    return true
end

-- Whether a UNIT_COMBAT action on you extends the leash of the mob that did it.
function Leash.HitsYou(action, school, moving)
    return not moving and school == PHYSICAL
        and (action == "WOUND" or action == "ABSORB" or action == "BLOCK")
end

function Leash.New()
    return setmetatable({ mobs = {}, joined = 0, pack = 0 }, Leash)
end

function Leash:Join(guid, name, level, now)
    if self.mobs[guid] then return end
    if not self.lastJoin or now - self.lastJoin > PACK_WINDOW then self.pack = self.pack + 1 end
    self.lastJoin = now
    self.joined = self.joined + 1
    local duration = Leash.Duration(level)
    self.mobs[guid] = { name = name, duration = duration, expires = now + duration,
        order = self.joined, pack = self.pack, visible = true }
end

-- threats: guid -> threat status, for every mob in sight (false when it's hidden).
function Leash:See(threats)
    for guid, mob in pairs(self.mobs) do
        mob.visible = threats[guid] ~= nil
        mob.attacking = (threats[guid] or 0) >= 2
    end
end

-- Something extended this mob's leash: it and its pack start over. A pack-mate out of
-- sight may have given up already, so it runs on.
function Leash:Hit(guid, now)
    local hit = self.mobs[guid]
    if not hit then return end
    for _, mob in pairs(self.mobs) do
        if mob == hit or (mob.pack == hit.pack and mob.visible) then mob.expires = now + mob.duration end
    end
end

-- You were hit. The game doesn't say by whom, so it counts for every mob on you.
function Leash:HitYou(now)
    for _, mob in pairs(self.mobs) do
        if mob.visible and mob.attacking then mob.expires = now + mob.duration end
    end
end

function Leash:Leave(guid) self.mobs[guid] = nil end

function Leash:Clear() self.mobs, self.lastJoin = {}, nil end

-- What to show, the longest left first: { name, seconds, visible }. Mobs with the same
-- number stay in the order they joined, so rows don't jump. Drops mobs out of sight
-- whose time is up.
function Leash:Rows(now, max)
    local rows = {}
    for guid, mob in pairs(self.mobs) do
        local seconds = math.max(0, math.ceil((mob.expires - now) * 10 - 0.001) / 10) -- tenths
        if seconds == 0 and not mob.visible then
            self.mobs[guid] = nil
        else
            rows[#rows + 1] = { name = mob.name, seconds = seconds, visible = mob.visible, order = mob.order }
        end
    end
    table.sort(rows, function(a, b)
        if a.seconds ~= b.seconds then return a.seconds > b.seconds end
        return a.order < b.order
    end)
    for i = #rows, max + 1, -1 do rows[i] = nil end
    return rows
end
