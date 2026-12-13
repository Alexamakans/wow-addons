-- Encounter state machine: open, reopen inside the grace period, carry, close, qualify, late kills.
-- Times are passed in: `now` is GetTime(), `server` is GetServerTime().
local _, ns = ...
local Log = ns.Log or {}
ns.Log = Log

Log.GRACE = 15
Log.CREDIT_WINDOW = 120

local CARRY = { SENT = true, AUTO_HIT = true, TARGETING_YOU = true }
local endAt -- GetTime() at which the open encounter closes, or nil

local function list() return ns.db.encounters end

function Log:Open()
    local encs = list()
    local last = encs[#encs]
    if last and last.open then return last end
end

local function copy(t)
    local c = {}
    for k, v in pairs(t) do c[k] = v end
    return c
end

local function carryInto(enc, server, skip)
    for _, prev in ipairs(list()) do
        if prev ~= skip and prev ~= enc and prev.ended and server - prev.ended <= Log.CREDIT_WINDOW then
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
    endAt = nil
    local o = self:Open()
    if o then return o end
    local encs = list()
    local last = encs[#encs]
    if last and not last.open and last.ended and server - last.ended < Log.GRACE then
        last.ended, last.open = nil, true
        last.t0 = now - (server - last.start) -- keep stamps right across a reload
        for guid, p in pairs(info.seen or {}) do
            if not last.participants[guid] then last.participants[guid] = p end
        end
        return last
    end
    local enc = {
        start = server, t0 = now, last = 0, open = true,
        recorder = info.recorder, self = info.self, zone = info.zone,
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
    if endAt and now > endAt then self:Close(server) end
end

function Log:Died(server) self:Close(server) end
function Log:EnteredInstance(server) self:Close(server) end

function Log:Resume(server)
    local enc = self:Open()
    if enc then self:Close(server, enc.start + (enc.last or 0)) end
end

function Log:Late(server, entry)
    if self:Open() then return false end
    local encs = list()
    for i = #encs, 1, -1 do
        local enc = encs[i]
        if enc.ended and server - enc.ended <= Log.CREDIT_WINDOW then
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
