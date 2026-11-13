-- The price store: per realm+faction group, per item, the current snapshot and
-- one summary per day for the last 7 days. Pure Lua; callers pass the time.
--
--   data.version, data.vendor[itemID] = copper, data.names[key] = item name (any group),
--   data.groups[group] = { lastScan, lastScanRequest, items = {
--       [key] = { cur = {l,m,h,q,t}, seen = {l,q,t}, ladder = {t, levels = {{unit,qty}}}, days = { [day] = {l,m,h,q} } } } }
local _, ns = ...

local DB = {}
DB.__index = DB
ns.DB = DB

local DAY = 86400
local KEEP = 7 -- days kept: today-6 .. today

local function dayOf(t) return math.floor(t / DAY) end

function DB.New(data)
    data.version = 1
    data.vendor = data.vendor or {}
    data.groups = data.groups or {}
    data.names = data.names or {}
    return setmetatable({ data = data }, DB)
end

local function group(self, name)
    local g = self.data.groups[name]
    if not g then
        g = { items = {} }
        self.data.groups[name] = g
    end
    return g
end

local function pruneDays(item, today)
    for day in pairs(item.days) do
        if day < today - (KEEP - 1) then item.days[day] = nil end
    end
end

-- partial = true records the items but leaves lastScan alone (the scan was
-- cut short, so items missing from it are not known to be gone).
function DB:RecordScan(name, byKey, t, partial)
    local g = group(self, name)
    local today = dayOf(t)
    for key, s in pairs(byKey) do
        local item = g.items[key]
        if not item then
            item = { days = {} }
            g.items[key] = item
        end
        item.days = item.days or {}
        item.cur = { l = s.l, m = s.m, h = s.h, q = s.q, t = t }
        item.days[today] = { l = s.l, m = s.m, h = s.h, q = s.q }
        pruneDays(item, today)
    end
    if not partial then g.lastScan = t end
end

function DB:RecordSeen(name, key, low, qty, t)
    local g = group(self, name)
    local item = g.items[key]
    if not item then
        item = { days = {} }
        g.items[key] = item
    end
    item.seen = { l = low, q = qty, t = t }
end

-- The price ladder of the latest scan: every listed price level, cheapest first.
-- levels is { {unit=, qty=}, ... } in any order; equal units are merged.
function DB:RecordLadder(name, key, levels, t)
    local g = group(self, name)
    local item = g.items[key]
    if not item then
        item = { days = {} }
        g.items[key] = item
    end
    local byUnit, merged = {}, {}
    for _, l in ipairs(levels) do
        local m = byUnit[l.unit]
        if m then
            m.qty = m.qty + l.qty
        else
            m = { unit = l.unit, qty = l.qty }
            byUnit[l.unit] = m
            merged[#merged + 1] = m
        end
    end
    table.sort(merged, function(a, b) return a.unit < b.unit end)
    item.ladder = { t = t, levels = merged }
end

function DB:ClearLadders(name)
    local g = self.data.groups[name]
    if not g then return end
    for _, item in pairs(g.items) do item.ladder = nil end
end

-- Cost in copper of the cheapest count units, and how many units are listed in
-- all. When fewer are listed the cost covers all of them. nil without a ladder.
function DB:CostFor(name, key, count)
    local g = self.data.groups[name]
    local item = g and g.items[key]
    local ladder = item and item.ladder
    if not ladder then return nil end
    local cost, left, available = 0, count, 0
    for _, l in ipairs(ladder.levels) do
        available = available + l.qty
        local take = math.min(left, l.qty)
        if take > 0 then
            cost = cost + take * l.unit
            left = left - take
        end
    end
    return cost, available
end

function DB:SetName(key, name)
    if key and name and name ~= "" then self.data.names[key] = name end
end
function DB:Name(key) return self.data.names[key] end

-- Every item key the group has data for.
function DB:Keys(name)
    local g = self.data.groups[name]
    local out = {}
    for key in pairs(g and g.items or {}) do out[#out + 1] = key end
    return out
end

function DB:SetVendor(itemID, unit) self.data.vendor[itemID] = unit end
function DB:Vendor(itemID) return self.data.vendor[itemID] end

-- A table, "none" (the latest full scan did not list the item) or nil (never seen).
function DB:Current(name, key)
    local g = self.data.groups[name]
    local item = g and g.items[key]
    if not item then return nil end
    local cur, seen = item.cur, item.seen
    -- A newer full scan than anything we know of this item means it was missed.
    local newest = math.max(cur and cur.t or 0, seen and seen.t or 0)
    if g.lastScan and g.lastScan > newest then return "none" end
    if not cur then
        if not seen then return nil end
        return { l = seen.l, q = seen.q, t = seen.t }
    end
    if seen and seen.t > cur.t then
        return { l = seen.l, m = cur.m, h = cur.h, q = seen.q, t = seen.t }
    end
    return cur
end

-- Means of l/m/h over the days present in today-6 .. today; n = days present.
function DB:Week(name, key, now)
    local g = self.data.groups[name]
    local item = g and g.items[key]
    if not item or not item.days then return nil end
    local today = dayOf(now)
    local l, m, h, n = 0, 0, 0, 0
    for day = today - (KEEP - 1), today do
        local d = item.days[day]
        if d then
            l, m, h, n = l + d.l, m + d.m, h + d.h, n + 1
        end
    end
    if n == 0 then return nil end
    return { l = l / n, m = m / n, h = h / n, n = n }
end

-- Drops days and records older than 7 days, then items left empty, then the names of
-- items no group has any more.
function DB:Prune(now)
    local today, cutoff = dayOf(now), now - KEEP * DAY
    local kept = {}
    for _, g in pairs(self.data.groups) do
        for key, item in pairs(g.items) do
            item.days = item.days or {}
            pruneDays(item, today)
            if item.cur and item.cur.t < cutoff then item.cur = nil end
            if item.seen and item.seen.t < cutoff then item.seen = nil end
            if item.ladder and item.ladder.t < cutoff then item.ladder = nil end
            if not item.cur and not item.seen and not item.ladder and next(item.days) == nil then
                g.items[key] = nil
            else
                kept[key] = true
            end
        end
    end
    for key in pairs(self.data.names) do
        if not kept[key] then self.data.names[key] = nil end
    end
end

function DB:LastScanRequest(name)
    local g = self.data.groups[name]
    return g and g.lastScanRequest
end

function DB:SetLastScanRequest(name, t)
    group(self, name).lastScanRequest = t
end
