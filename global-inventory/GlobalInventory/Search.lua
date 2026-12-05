-- Search: the row list for the search window, ranked by ns.FuzzyScore (Common.lua).
-- Touches no WoW globals.
local _, ns = ...

local Search = {}
ns.Search = Search

local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function byScoreThenName(a, b)
    if a.score ~= b.score then return a.score > b.score end
    return a.lower < b.lower
end

-- expanded is a set of itemIDs whose per-character rows are listed under the item row.
-- opts go to store:Count; an item none of whose copies are left is not listed.
function Search.Rows(store, group, query, expanded, now, opts)
    local q = trim(query or "")
    local found = {}
    for _, id in ipairs(store:ItemIDs(group)) do
        local info = store:ItemInfo(id) or {}
        local name = info.name or ("item:" .. id)
        local score = 0
        if q ~= "" then score = ns.FuzzyScore(q, name) end
        if score then
            found[#found + 1] = { score = score, lower = name:lower(), id = id, name = name, info = info }
        end
    end
    table.sort(found, byScoreThenName)

    local rows = {}
    for _, f in ipairs(found) do
        local total, entries = store:Count(f.id, group, opts)
        if total > 0 then
            local open = expanded and expanded[f.id] and true or false
            rows[#rows + 1] = { kind = "item", itemID = f.id, name = f.name, quality = f.info.quality,
                icon = f.info.icon, link = f.info.link, total = total, expanded = open }
            if open then
                table.sort(entries, function(a, b)
                    local na, nb = (a.name or ""):lower(), (b.name or ""):lower()
                    if na ~= nb then return na < nb end
                    return a.guid < b.guid
                end)
                for _, entry in ipairs(entries) do
                    rows[#rows + 1] = { kind = "char", itemID = f.id, guid = entry.guid, name = entry.name,
                        total = entry.total,
                        text = ns.Format.Breakdown(entry, store:Char(entry.guid), now, " · ") }
                end
            end
        end
    end
    return rows
end
