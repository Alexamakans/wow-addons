-- Search: pure-Lua fuzzy matching with tiered scoring, and the row list for the search
-- window. Touches no WoW globals.
local _, ns = ...

local Search = {}
ns.Search = Search

-- Tiers, best first. Within-tier refinement stays below 1 so it never crosses a tier.
local EXACT, PREFIX, WORD_START, SUBSTRING, SUBSEQUENCE = 5, 4, 3, 2, 1

local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Position of the first match of q at the start of a word after the first, or nil.
local function wordStart(name, q)
    local from = 2
    while true do
        local i = name:find(q, from, true)
        if not i then return nil end
        if i > 1 and not name:sub(i - 1, i - 1):match("%w") then return i end
        from = i + 1
    end
end

-- Higher is better, nil means no match. Case-insensitive.
function Search.Score(query, name)
    local q, n = trim(query):lower(), name:lower()
    if q == "" then return nil end
    if n == q then return EXACT end
    if n:sub(1, #q) == q then return PREFIX end
    if wordStart(n, q) then return WORD_START end
    if n:find(q, 1, true) then return SUBSTRING end
    -- Subsequence: tighter span scores higher.
    local pos, first = 0, nil
    for i = 1, #q do
        pos = n:find(q:sub(i, i), pos + 1, true)
        if not pos then return nil end
        first = first or pos
    end
    return SUBSEQUENCE + 0.5 / (pos - first + 1)
end

local function byScoreThenName(a, b)
    if a.score ~= b.score then return a.score > b.score end
    return a.lower < b.lower
end

-- expanded is a set of itemIDs whose per-character rows are listed under the item row.
function Search.Rows(store, group, query, expanded, now)
    local q = trim(query or "")
    local found = {}
    for _, id in ipairs(store:ItemIDs(group)) do
        local info = store:ItemInfo(id) or {}
        local name = info.name or ("item:" .. id)
        local score = 0
        if q ~= "" then score = Search.Score(q, name) end
        if score then
            found[#found + 1] = { score = score, lower = name:lower(), id = id, name = name, info = info }
        end
    end
    table.sort(found, byScoreThenName)

    local rows = {}
    for _, f in ipairs(found) do
        local total, entries = store:Count(f.id, group)
        local open = expanded and expanded[f.id] and true or false
        rows[#rows + 1] = { kind = "item", itemID = f.id, name = f.name, quality = f.info.quality,
            icon = f.info.icon, link = f.info.link, total = total, expanded = open }
        if open then
            table.sort(entries, function(a, b)
                if a.total ~= b.total then return a.total > b.total end
                return (a.name or ""):lower() < (b.name or ""):lower()
            end)
            for _, entry in ipairs(entries) do
                rows[#rows + 1] = { kind = "char", itemID = f.id, guid = entry.guid, name = entry.name,
                    total = entry.total,
                    text = ns.Format.Breakdown(entry, store:Char(entry.guid), now, " · ") }
            end
        end
    end
    return rows
end
