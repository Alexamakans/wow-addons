-- Search: the rows of the search window (/av), every item with auction data in the group,
-- best fuzzy match first (ns.FuzzyScore, Common.lua). Pure Lua; callers pass the time.
local _, ns = ...

local Search = {}
ns.Search = Search

local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Named items before unnamed ones, then score, then name.
local function order(a, b)
    if a.unnamed ~= b.unnamed then return not a.unnamed end
    if a.score ~= b.score then return a.score > b.score end
    if a.lower ~= b.lower then return a.lower < b.lower end
    return a.key < b.key
end

-- nameOf(key) returns the item's name, or nil when it isn't known (yet): such an item
-- is listed as "item:<id>" with unnamed = true, and only when the query is empty.
-- Rows: { key, itemID, name, unnamed, low, med, week (the 7-day median), none (the
-- latest full scan didn't list it) }.
function Search.Rows(db, group, query, nameOf, now)
    local q = trim(query or "")
    local rows = {}
    for _, key in ipairs(db:Keys(group)) do
        local name = nameOf(key)
        local itemID = tonumber(key:match("^(%d+)"))
        local score = 0
        if q ~= "" then score = name and ns.FuzzyScore(q, name) or nil end
        if score then
            local cur = db:Current(group, key)
            local week = db:Week(group, key, now)
            local row = { key = key, itemID = itemID, name = name or ("item:" .. key), unnamed = name == nil,
                score = score, none = cur == "none", week = week and week.m }
            row.lower = row.name:lower()
            if type(cur) == "table" then row.low, row.med = cur.l, cur.m end
            rows[#rows + 1] = row
        end
    end
    table.sort(rows, order)
    return rows
end
