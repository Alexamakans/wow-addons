-- Encounter state machine: open, reopen inside the grace period, carry, close, qualify, late kills.
-- Times are passed in: `now` is GetTime(), `server` is GetServerTime().
-- Nothing is written until this client session has resumed (Resume) or opened an
-- encounter: an open encounter saved by an earlier session has a t0 from that session.
local _, ns = ...
local Log = ns.Log or {}
ns.Log = Log

Log.GRACE = 15
Log.CREDIT_WINDOW = 120
Log.STALE = 60 -- s: a saved open encounter idle this long is closed, not continued, on Resume

local CARRY = { SENT = true, AUTO_HIT = true, TARGETING_YOU = true }
local endAt -- GetTime() at which the open encounter closes, or nil
local live = false -- this client session has resumed or opened an encounter

local function list() return ns.db.encounters end

-- An unreadable name (nil) can't tell characters apart, so it matches.
local function sameRecorder(a, b) return a == nil or b == nil or a == b end

-- The last encounter if it's open, whichever session opened it.
local function stored()
    local encs = list()
    local last = encs[#encs]
    if last and last.open then return last end
end

function Log:Open()
    if live then return stored() end
end

local function copy(t)
    local c = {}
    for k, v in pairs(t) do c[k] = v end
    return c
end

local function carryInto(enc, server, skip)
    for _, prev in ipairs(list()) do
        if prev ~= skip and prev ~= enc and prev.ended and server - prev.ended <= Log.CREDIT_WINDOW
            and sameRecorder(prev.recorder, enc.recorder) then
            local shift = prev.start - enc.start
            for _, entry in ipairs(prev.events or {}) do
                if CARRY[entry.e] then
                    local c = copy(entry)
                    c.t = entry.t + shift
                    enc.carry[#enc.carry + 1] = c
                end
            end
            for guid, p in pairs(prev.participants or {}) do
                if not enc.participants[guid] then enc.participants[guid] = copy(p) end
            end
        end
    end
end

function Log:CombatStarted(now, server, info)
    if not live then self:Resume(now, server, true, info.recorder) end
    endAt = nil
    local o = self:Open()
    if o then return o end
    local encs = list()
    local last = encs[#encs]
    if last and not last.open and last.ended and server - last.ended < Log.GRACE
        and sameRecorder(last.recorder, info.recorder) then
        last.ended, last.open = nil, true
        last.t0 = now - (server - last.start) -- keep stamps right across a reload
        for guid, p in pairs(info.seen or {}) do
            if not last.participants[guid] then last.participants[guid] = p end
        end
        return last
    end
    local enc = {
        start = server, t0 = now, last = 0, open = true,
        recorder = info.recorder, self = info.self, group = info.group, zone = info.zone,
        participants = info.seen or {}, carry = {}, events = {},
    }
    carryInto(enc, server)
    encs[#encs + 1] = enc
    return enc
end

function Log:CombatEnded(now)
    if self:Open() then endAt = now + Log.GRACE end
end

function Log:Add(now, entry)
    local enc = self:Open()
    if not enc then return end
    entry.t = now - enc.t0
    enc.events[#enc.events + 1] = entry
    enc.last = entry.t
end

function Log:Close(server, endedAt)
    local enc = self:Open()
    if not enc then return end
    endAt = nil
    enc.open = nil
    enc.ended = endedAt or server
    enc.pvp = ns.Summary.Qualifies(enc) and true or false
    if enc.pvp then
        ns.Summary.Close(enc)
    else
        local encs = list()
        for i = #encs, 1, -1 do
            if encs[i] == enc then table.remove(encs, i) break end
        end
    end
end

function Log:Tick(now, server)
    if live and endAt and now > endAt then self:Close(server) end
end

function Log:Died(server) self:Close(server) end
function Log:EnteredInstance(server) self:Close(server) end

-- Once per client session, at its first PLAYER_ENTERING_WORLD. An open encounter saved
-- by an earlier session is closed at its last entry if this is a login, another
-- character, or it has been idle over STALE; otherwise (a /reload) it carries on, its
-- t0 rebased from the saved server-time start, as GetTime() may differ.
function Log:Resume(now, server, initial, recorder)
    if live then return end
    live = true
    local enc = stored()
    if not enc then return end
    local lastAt = enc.start + (enc.last or 0)
    if initial or not sameRecorder(enc.recorder, recorder) or server - lastAt > Log.STALE then
        self:Close(server, lastAt)
    else
        enc.t0 = now - (server - enc.start)
    end
end

function Log:Late(server, entry, recorder)
    if not live or self:Open() then return false end
    local encs = list()
    for i = #encs, 1, -1 do
        local enc = encs[i]
        if enc.ended and server - enc.ended <= Log.CREDIT_WINDOW and sameRecorder(enc.recorder, recorder) then
            local p = enc.participants
            if (entry.guid and p[entry.guid]) or (entry.target and p[entry.target]) then
                entry.t = server - enc.start
                enc.events[#enc.events + 1] = entry
                if entry.t > (enc.last or 0) then enc.last = entry.t end
                ns.Summary.Close(enc)
                return true
            end
        end
    end
    return false
end
