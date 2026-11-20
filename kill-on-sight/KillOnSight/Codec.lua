-- Wire format for KillOnSight addon messages (pure; no game calls).
local _, ns = ...

local Codec = {}
ns.Codec = Codec

Codec.PREFIX = "KOS1"
Codec.MAX = 255
Codec.REASON_MAX = 100
-- Most chunks in a full list, for sender and receiver alike. At the transport's
-- 1 message/s this sends in under a minute.
Codec.MAX_CHUNKS = 48
local ZONE_MAX = 40

function Codec.Clean(s)
    if s == nil then return "" end
    return (tostring(s):gsub("[|~;\r\n]", ""))
end

-- Cut to at most max bytes without splitting a UTF-8 character.
local function cut(s, max)
    if #s <= max then return s end
    local n = max
    while n > 0 do
        local b = s:byte(n + 1)
        if b and b >= 0x80 and b < 0xC0 then n = n - 1 else break end
    end
    return s:sub(1, n)
end

function Codec.CapReason(s)
    return cut(Codec.Clean(s), Codec.REASON_MAX)
end

local function num(v)
    if v == nil then return "" end
    return tostring(v)
end

local function str(v)
    return Codec.Clean(v)
end

local function entryString(e, reasonMax)
    return table.concat({
        str(e.name), num(e.added), num(e.level), str(e.class), str(e.race), cut(Codec.Clean(e.reason), reasonMax),
    }, "~")
end

function Codec.Hello(owner, rev, label)
    return table.concat({ "H", str(owner), num(rev), str(label) }, "|")
end

function Codec.Query(owner)
    return "Q|" .. str(owner)
end

function Codec.Add(owner, rev, e)
    return table.concat({
        "A", str(owner), num(rev), str(e.name), num(e.added), num(e.level),
        str(e.class), str(e.race), Codec.CapReason(e.reason),
    }, "|")
end

function Codec.Del(owner, rev, name)
    return table.concat({ "D", str(owner), num(rev), str(name) }, "|")
end

function Codec.Sight(owner, name, s)
    return table.concat({
        "S", str(owner), str(name), num(s.time), cut(str(s.zone), ZONE_MAX),
        num(s.level), str(s.class), str(s.race),
    }, "|")
end

-- Whole entries per chunk; header sized for the worst case index/count digits.
local function pack(owner, rev, entries, reasonMax)
    local digits = #tostring(math.max(#entries, 1))
    local headLen = #table.concat({ "F", str(owner), num(rev), ("9"):rep(digits), ("9"):rep(digits), "" }, "|")
    local groups, cur, len = {}, {}, headLen
    for _, e in ipairs(entries) do
        local s = entryString(e, reasonMax)
        local add = #s + (#cur > 0 and 1 or 0)
        if #cur > 0 and len + add > Codec.MAX then
            groups[#groups + 1] = cur
            cur, len, add = {}, headLen, #s
        end
        cur[#cur + 1] = s
        len = len + add
    end
    groups[#groups + 1] = cur
    local out = {}
    for i, g in ipairs(groups) do
        out[i] = table.concat({ "F", str(owner), num(rev), i, #groups, table.concat(g, ";") }, "|")
    end
    return out
end

local function newestFirst(a, b) return (a.added or 0) > (b.added or 0) end

-- The full list in at most MAX_CHUNKS chunks. A list too long for that goes with
-- shorter reasons, then none, then only its newest entries.
function Codec.Full(owner, rev, entries)
    for _, reasonMax in ipairs({ Codec.REASON_MAX, 30, 0 }) do
        local chunks = pack(owner, rev, entries, reasonMax)
        if #chunks <= Codec.MAX_CHUNKS then return chunks end
    end
    local sorted = {}
    for i, e in ipairs(entries) do sorted[i] = e end
    table.sort(sorted, newestFirst)
    local n = #sorted
    while true do
        n = math.floor(n * 0.9)
        local some = {}
        for i = 1, n do some[i] = sorted[i] end
        local chunks = pack(owner, rev, some, 0)
        if #chunks <= Codec.MAX_CHUNKS then return chunks end
    end
end

-- Split keeping empty fields.
local function split(s, sep)
    local out, pos = {}, 1
    while true do
        local a = s:find(sep, pos, true)
        if not a then out[#out + 1] = s:sub(pos); break end
        out[#out + 1] = s:sub(pos, a - 1)
        pos = a + #sep
    end
    return out
end

local function opt(s) if s == "" then return nil end return s end

-- Optional number: false when present but not numeric.
local function optNum(s)
    if s == "" then return nil end
    return tonumber(s) or false
end

local function decodeEntry(f)
    if #f ~= 6 or f[1] == "" then return nil end
    local added, level = optNum(f[2]), optNum(f[3])
    if added == false or level == false then return nil end
    return { name = f[1], added = added, level = level, class = opt(f[4]), race = opt(f[5]), reason = opt(f[6]) }
end

function Codec.Decode(msg)
    if type(msg) ~= "string" or msg == "" then return nil end
    local f = split(msg, "|")
    local t, owner = f[1], f[2]
    if not owner or owner == "" then return nil end
    if t == "Q" then
        if #f ~= 2 then return nil end
        return { type = "Q", owner = owner }
    end
    if t == "S" then
        if #f ~= 8 or f[3] == "" then return nil end
        local time, level = tonumber(f[4]), optNum(f[6])
        if not time or level == false then return nil end
        return { type = "S", owner = owner, name = f[3],
            sighting = { time = time, zone = opt(f[5]), level = level, class = opt(f[7]), race = opt(f[8]) } }
    end
    local rev = tonumber(f[3])
    if not rev then return nil end
    if t == "H" then
        if #f ~= 4 then return nil end
        return { type = "H", owner = owner, rev = rev, label = opt(f[4]) }
    elseif t == "D" then
        if #f ~= 4 or f[4] == "" then return nil end
        return { type = "D", owner = owner, rev = rev, name = f[4] }
    elseif t == "A" then
        if #f ~= 9 then return nil end
        local e = decodeEntry({ f[4], f[5], f[6], f[7], f[8], f[9] })
        if not e then return nil end
        return { type = "A", owner = owner, rev = rev, entry = e }
    elseif t == "F" then
        if #f ~= 6 then return nil end
        local i, n = tonumber(f[4]), tonumber(f[5])
        if not i or not n then return nil end
        local entries = {}
        if f[6] ~= "" then
            for _, s in ipairs(split(f[6], ";")) do
                local e = decodeEntry(split(s, "~"))
                if not e then return nil end
                entries[#entries + 1] = e
            end
        end
        return { type = "F", owner = owner, rev = rev, i = i, n = n, entries = entries }
    end
    return nil
end
