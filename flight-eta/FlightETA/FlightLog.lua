-- Every flight taken, newest last, for features to come (recent routes, stats,
-- re-deriving timings from raw flights). Pure Lua.
--   data.log[i] = { guid, nodes, at = time() at take-off, seconds, copper, ff,
--                   b = build, resumed = true when it ran through a logout or reload,
--                   landed = true at the last stop, false short of it (early landing,
--                   death, teleport); seconds and landed are nil for a flight saved at
--                   logout that wasn't still going on login }
local _, ns = ...
local FlightLog = {}
ns.FlightLog = FlightLog

FlightLog.KEEP = 10000

function FlightLog.Init(data)
    data.log = data.log or {}
    return data
end

function FlightLog.Add(data, entry)
    local log = data.log
    log[#log + 1] = entry
    while #log > FlightLog.KEEP do table.remove(log, 1) end
end
