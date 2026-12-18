-- The loot store, pure Lua. One store is saved (all time); another, the same shape,
-- lives in memory for this session.
--
-- data.chars[<character>].sources[<source key>] =
--     { loots, copper, first, last, items = { [itemKey] = { n = count, k = loots, g = got } } }
-- n counts everything that dropped (in a group, items others won too); g what you
-- received yourself (nil before that was tracked). copper is always your own money.
-- data.names[<source key>] = label, data.vendor[<itemID>] = sell price in copper,
-- data.where[<source key>] = zone it was last looted in (a label while it has no name),
-- data.quality[<itemID>] = item quality, as the loot window gave it,
-- data.seen = { [guid] = time }: corpses and objects already counted (kept a while,
-- so a /reload doesn't count an open corpse again).
local _, ns = ...

local Store = {}
Store.__index = Store
ns.Store = Store

local SEEN_KEEP = 30 * 60

function Store.New(data)
    data.chars = data.chars or {}
    data.names = data.names or {}
    data.vendor = data.vendor or {}
    data.seen = data.seen or {}
    data.quality = data.quality or {}
    data.where = data.where or {}
    return setmetatable({ data = data }, Store)
end

function Store:SetName(key, label)
    if label and label ~= "" then self.data.names[key] = label end
end

function Store:Name(key)
    return self.data.names[key]
end

function Store:SetWhere(key, zone)
    if zone and zone ~= "" then self.data.where[key] = zone end
end

function Store:Where(key)
    return self.data.where[key]
end

function Store:SetVendorPrice(itemID, price)
    if itemID and price then self.data.vendor[itemID] = price end
end

function Store:VendorPrice(itemID)
    return self.data.vendor[itemID]
end

function Store:SetQuality(itemID, quality)
    if itemID and quality then self.data.quality[itemID] = quality end
end

function Store:Quality(itemID)
    return self.data.quality[itemID]
end

function Store:WasSeen(guid)
    return self.data.seen[guid] ~= nil
end

-- Whether a GUID was already counted; marks it counted. Old marks are dropped.
function Store:Seen(guid, now)
    local seen = self.data.seen
    for g, t in pairs(seen) do
        if now - t > SEEN_KEEP then seen[g] = nil end
    end
    if seen[guid] then return true end
    seen[guid] = now
    return false
end

-- One loot of a source: items is { [itemKey] = count }, copper the money taken.
function Store:Record(char, key, items, copper, now)
    local c = self.data.chars[char]
    if not c then
        c = { sources = {} }
        self.data.chars[char] = c
    end
    local s = c.sources[key]
    if not s then
        s = { loots = 0, copper = 0, first = now, items = {} }
        c.sources[key] = s
    end
    s.loots = s.loots + 1
    s.copper = s.copper + (copper or 0)
    s.last = now
    for itemKey, count in pairs(items) do
        local it = s.items[itemKey]
        if not it then
            it = { n = 0, k = 0 }
            s.items[itemKey] = it
        end
        it.n = it.n + count
        it.k = it.k + 1
    end
end

-- Counts items you received from a source's loot (after the window opened: a roll
-- you won lands later). Only items it dropped are counted.
function Store:AddGot(char, key, itemKey, count)
    local c = self.data.chars[char]
    local s = c and c.sources[key]
    local it = s and s.items[itemKey]
    if it then it.g = (it.g or 0) + count end
end

-- Adds money to a source's latest loot (money arrives after the window opens).
function Store:AddCopper(char, key, copper)
    local c = self.data.chars[char]
    local s = c and c.sources[key]
    if s then s.copper = s.copper + copper end
end

function Store:Forget(char, key)
    if char then
        local c = self.data.chars[char]
        if c then c.sources[key] = nil end
    else
        for _, c in pairs(self.data.chars) do c.sources[key] = nil end
    end
end

-- Removes one item from a source's drops (one character's, or every character's when char
-- is nil). The loots stay counted: the source was still looted, so the other items' drop
-- chances don't change.
function Store:ForgetItem(char, key, itemKey)
    for name, c in pairs(self.data.chars) do
        local s = (not char or name == char) and c.sources[key]
        if s then s.items[itemKey] = nil end
    end
end

-- Sources of one character (char) or all of them merged (char nil):
-- { [key] = { loots, copper, first, last, items } }. Merged entries are copies.
function Store:Sources(char)
    if char then
        local c = self.data.chars[char]
        return c and c.sources or {}
    end
    local out = {}
    for _, c in pairs(self.data.chars) do
        for key, s in pairs(c.sources) do
            local m = out[key]
            if not m then
                m = { loots = 0, copper = 0, first = s.first, last = s.last, items = {} }
                out[key] = m
            end
            m.loots = m.loots + s.loots
            m.copper = m.copper + s.copper
            if s.first and (not m.first or s.first < m.first) then m.first = s.first end
            if s.last and (not m.last or s.last > m.last) then m.last = s.last end
            for itemKey, it in pairs(s.items) do
                local mi = m.items[itemKey]
                if not mi then
                    mi = { n = 0, k = 0 }
                    m.items[itemKey] = mi
                end
                mi.n = mi.n + it.n
                mi.k = mi.k + it.k
                if it.g then mi.g = (mi.g or 0) + it.g end
            end
        end
    end
    return out
end

-- The value of a source: its money plus each item's count times valueOf(itemKey)
-- (nil counts as 0). With mine, only the items you received count.
function Store.Value(source, valueOf, mine)
    local total = source.copper
    for itemKey, it in pairs(source.items) do
        local n = mine and (it.g or 0) or it.n
        total = total + n * (valueOf(itemKey) or 0)
    end
    return total
end

-- Rows for the source list, best match first; with no query, by value then loots.
-- nameOf(key) is a source's label, itemName(itemKey) an item's name or nil.
-- A source matches by its own name, or by an item it gave (the row then carries
-- that item as match, the best-matching one).
-- Rows: { key, name, source, value, mine, score, match = itemKey or nil }; mine is the
-- value of what you received.
function Store.List(sources, query, nameOf, itemName, valueOf)
    local rows = {}
    local searching = query and query:match("%S")
    for key, s in pairs(sources) do
        local name = nameOf(key)
        local row = { key = key, name = name, source = s, value = Store.Value(s, valueOf),
            mine = Store.Value(s, valueOf, true) }
        if searching then
            row.score = ns.FuzzyScore(query, name)
            for itemKey in pairs(s.items) do
                local iname = itemName(itemKey)
                local score = iname and ns.FuzzyScore(query, iname)
                if score and (not row.score or score > row.score) then
                    row.score, row.match = score, itemKey
                end
            end
        end
        if not searching or row.score then rows[#rows + 1] = row end
    end
    table.sort(rows, function(a, b)
        if searching and a.score ~= b.score then return a.score > b.score end
        if a.value ~= b.value then return a.value > b.value end
        if a.source.loots ~= b.source.loots then return a.source.loots > b.source.loots end
        return a.name < b.name
    end)
    return rows
end
