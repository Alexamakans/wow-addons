-- Format: text helpers for GlobalInventory. Per-character location breakdowns, stale-data
-- ages and tooltip lines. Pure Lua: touches no WoW globals.
local _, ns = ...

local Format = {}
ns.Format = Format

local STALE_AFTER = 86400
local LOCS = { "bags", "bank", "mail", "equipped" }
local AGED = { bank = true, mail = true }

-- Whole days once data is older than a day, nil while it is fresh.
function Format.Age(seconds)
    if seconds < STALE_AFTER then return nil end
    return math.floor(seconds / STALE_AFTER) .. "d"
end

-- entry is a Store:Count entry, char is the Store:Char record it came from.
function Format.Breakdown(entry, char, now, sep)
    local held = 0
    for _, loc in ipairs(LOCS) do
        if entry[loc] then held = held + 1 end
    end
    local parts = {}
    for _, loc in ipairs(LOCS) do
        local count = entry[loc]
        if count then
            local part = held == 1 and loc or (loc .. " " .. count)
            if AGED[loc] then
                local age = Format.Age(now - char.loc[loc].time)
                if age then part = part .. " (" .. age .. ")" end
            end
            parts[#parts + 1] = part
        end
    end
    return table.concat(parts, sep)
end

-- Current character first, then by total (most first), then by name.
function Format.TooltipLines(total, entries, store, currentGuid, now)
    if total == 0 then return {} end
    local sorted = {}
    for i, entry in ipairs(entries) do sorted[i] = entry end
    table.sort(sorted, function(a, b)
        local aCur, bCur = a.guid == currentGuid, b.guid == currentGuid
        if aCur ~= bCur then return aCur end
        if a.total ~= b.total then return a.total > b.total end
        return a.name:lower() < b.name:lower()
    end)
    local lines = { { "Total", total } }
    for _, entry in ipairs(sorted) do
        local breakdown = Format.Breakdown(entry, store:Char(entry.guid), now, ", ")
        lines[#lines + 1] = { "  " .. entry.name, entry.total .. "  (" .. breakdown .. ")" }
    end
    return lines
end
