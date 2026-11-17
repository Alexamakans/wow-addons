-- Saved flight timings and trip ETAs. Pure Lua.
--   data.legs[key]  = { ff = {sample…}, base = {sample…} }   key "from>to"
--   data.spans[key] = the same, for legs timed together          key "a>b>c…"
-- "ff" timings were flown with Frequent Flier (+20% flight speed), "base" without.
-- A sample is { s = seconds, b = build, t = time() } (Core's ns.Stamp), or a bare
-- number of seconds when saved before samples had stamps.
local _, ns = ...
local Timings = {}
ns.Timings = Timings

local KEEP = 5      -- timings kept per leg and status
local FACTOR = 1.2  -- Frequent Flier's speed bonus

function Timings.Init(data)
    data.legs = data.legs or {}
    data.spans = data.spans or {}
    return data
end

function Timings.Key(nodes)
    return table.concat(nodes, ">")
end

local function status(ff)
    return ff and "ff" or "base"
end

-- stamp (optional): { b = build, t = time() }.
function Timings.Record(data, nodes, ff, seconds, stamp)
    local into = #nodes == 2 and data.legs or data.spans
    local key = Timings.Key(nodes)
    local entry = into[key]
    if not entry then
        entry = {}
        into[key] = entry
    end
    local list = entry[status(ff)]
    if not list then
        list = {}
        entry[status(ff)] = list
    end
    list[#list + 1] = { s = seconds, b = stamp and stamp.b, t = stamp and stamp.t }
    while #list > KEEP do table.remove(list, 1) end
end

function Timings.Median(list)
    if not list or #list == 0 then return nil end
    local sorted = {}
    for i, v in ipairs(list) do sorted[i] = type(v) == "table" and v.s or v end
    table.sort(sorted)
    local n = #sorted
    if n % 2 == 1 then return sorted[(n + 1) / 2] end
    return (sorted[n / 2] + sorted[n / 2 + 1]) / 2
end

-- An entry's time for status ff: its own timings, else the other status's converted
-- (an estimate). Returns seconds, estimated; nil without timings.
local function timeOf(entry, ff)
    if not entry then return nil end
    local own = Timings.Median(entry[status(ff)])
    if own then return own, false end
    local other = Timings.Median(entry[status(not ff)])
    if other then return ff and other / FACTOR or other * FACTOR, true end
    return nil
end

local function slice(nodes, i, j)
    local out = {}
    for n = i, j do out[#out + 1] = nodes[n] end
    return out
end

-- A trip through nodes split into the parts its time comes from, in order:
-- { nodes = {…}, seconds = n or nil, estimated = bool, span = bool, why }; why says what
-- makes it an estimate: "ff" (other Frequent Flier status, converted), "reverse",
-- "reverse-ff" (both). Each leg: its own
-- timing (same status, else converted), else the reverse leg's (an estimate), else the
-- longest span starting there. An untimed leg has no seconds; the walk goes on after it.
function Timings.Parts(data, nodes, ff)
    local parts = {}
    local i = 1
    while i < #nodes do
        local a, b = nodes[i], nodes[i + 1]
        local t, est = timeOf(data.legs[a .. ">" .. b], ff)
        local why = est and "ff" or nil
        if not t then
            local converted
            t, converted = timeOf(data.legs[b .. ">" .. a], ff)
            est = t ~= nil
            why = t and (converted and "reverse-ff" or "reverse") or nil
        end
        local step, span = 1, false
        if not t then
            for j = #nodes, i + 2, -1 do
                t, est = timeOf(data.spans[Timings.Key(slice(nodes, i, j))], ff)
                if t then step, span, why = j - i, true, est and "ff" or nil; break end
            end
        end
        parts[#parts + 1] = { nodes = slice(nodes, i, i + step), seconds = t, estimated = est or false, span = span,
            why = why }
        i = i + step
    end
    return parts
end

-- The ETA of a trip through nodes, in seconds, and whether any part is an estimate.
-- Nil when any part is untimed.
function Timings.Trip(data, nodes, ff)
    local total, estimated = 0, false
    for _, part in ipairs(Timings.Parts(data, nodes, ff)) do
        if not part.seconds then return nil end
        total = total + part.seconds
        estimated = estimated or part.estimated
    end
    return total, estimated
end

function Timings.FormatTime(seconds)
    local s = math.max(0, math.floor(seconds + 0.5))
    local h, m = math.floor(s / 3600), math.floor(s % 3600 / 60)
    s = s % 60
    if h > 0 then return ("%d:%02d:%02d"):format(h, m, s) end
    return ("%d:%02d"):format(m, s)
end
