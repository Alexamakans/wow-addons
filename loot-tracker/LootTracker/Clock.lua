-- The gold per hour bar's clock, pure Lua. It counts seconds only while started (by the
-- first loot after a reset) and not paused, and only between Ticks of one login: the
-- gap from the last Tick before a logout or /reload to the first one after isn't counted.
-- saved = { seconds, started, paused } is kept in LootTrackerDB; now is GetTime().
local _, ns = ...
local Clock = {}
Clock.__index = Clock
ns.Clock = Clock

function Clock.New(saved)
    saved.seconds = saved.seconds or 0
    saved.started = saved.started == true
    saved.paused = saved.paused == true
    return setmetatable({ saved = saved }, Clock)
end

function Clock:Tick(now)
    local s = self.saved
    if s.started and not s.paused and self.last then s.seconds = s.seconds + (now - self.last) end
    self.last = now
end

-- Starts counting, unless paused or already started.
function Clock:Start(now)
    local s = self.saved
    if s.paused or s.started then return end
    s.started = true
    self.last = now
end

function Clock:Pause(now)
    self:Tick(now)
    self.saved.paused = true
end

function Clock:Resume(now)
    self.saved.paused = false
    self.last = now
end

function Clock:Reset()
    self.saved.seconds, self.saved.started, self.saved.paused = 0, false, false
    self.last = nil
end

-- Seconds counted up to the last Tick.
function Clock:Seconds()
    return self.saved.seconds
end

function Clock:Counting()
    return not self.saved.paused
end

-- Copper per hour, or nil under a minute (too early to say).
function Clock.Rate(copper, seconds)
    if not seconds or seconds < 60 then return nil end
    return copper * 3600 / seconds
end
