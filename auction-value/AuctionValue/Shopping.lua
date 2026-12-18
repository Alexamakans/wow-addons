-- Shopping needs and merge: pure logic, no game calls.
local _, ns = ...

local Shopping = {}
ns.Shopping = Shopping

local function itemIDOf(key)
    return tonumber(key:match("^(%d+)"))
end

-- Rows still to buy per shown list line. `have` is key -> owned; `fromStock` is
-- itemID -> copies other sources already use (plain keys only).
function Shopping.ListRows(lists, have, fromStock)
    local left, rows = {}, {}
    for _, list in ipairs(lists) do
        if list.show ~= false then
            for _, item in ipairs(list.items) do
                local key = item.key
                if left[key] == nil then
                    local owned = have[key] or 0
                    if not key:find(":", 1, true) then
                        owned = owned - ((fromStock and fromStock[itemIDOf(key)]) or 0)
                    end
                    left[key] = math.max(0, owned)
                end
                local taken = math.min(item.want, left[key])
                left[key] = left[key] - taken
                local count = item.want - taken
                if count > 0 then
                    rows[#rows + 1] = { key = key, itemID = itemIDOf(key), count = count, source = list.name }
                end
            end
        end
    end
    return rows
end

local function before(a, b)
    local ap, bp = a.cost ~= nil, b.cost ~= nil
    if ap ~= bp then return ap end
    if ap and a.cost ~= b.cost then return a.cost > b.cost end
    if a.itemID ~= b.itemID then return (a.itemID or 0) < (b.itemID or 0) end
    if a.key ~= b.key then return a.key < b.key end
    return (a.parts[1].source or "") < (b.parts[1].source or "")
end

function Shopping.Merge(rows, consolidated)
    local out, byKey = {}, {}
    for _, r in ipairs(rows) do
        local part = { source = r.source, count = r.count, note = r.note, kind = r.kind }
        local o = consolidated and byKey[r.key]
        if o then
            o.count = o.count + r.count
            if o.cost ~= nil then o.cost = r.cost ~= nil and o.cost + r.cost or nil end
            if r.available and (not o.available or r.available > o.available) then o.available = r.available end
            o.parts[#o.parts + 1] = part
        else
            o = { key = r.key, itemID = r.itemID, count = r.count, cost = r.cost,
                available = r.available, parts = { part } }
            out[#out + 1] = o
            if consolidated then byKey[r.key] = o end
        end
    end
    table.sort(out, before)
    return out
end
