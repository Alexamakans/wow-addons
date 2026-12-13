-- Queue: per-character craft queues and the "Draw from" choice: an account-wide opt-out
-- plus per-character overrides of it. Pure Lua:
-- touches no WoW globals; `now` is passed in.
local _, ns = ...

local Queue = {}
ns.Queue = Queue
Queue.__index = Queue

-- data.queues[guid] = { created = t, entries = { { recipeID, remaining }, ... } }
-- data.optOut[guid] = true
-- data.overrides[viewer][guid] = true | false: what viewer (the logged-in character) uses
-- instead of the account value; absent follows it.
function Queue.New(data)
    data.queues = data.queues or {}
    data.optOut = data.optOut or {}
    data.overrides = data.overrides or {}
    return setmetatable({ data = data }, Queue)
end

local function find(queue, recipeID)
    for i, e in ipairs(queue.entries) do
        if e.recipeID == recipeID then return i, e end
    end
end

-- Drops a queue that has no entries left.
local function prune(self, guid)
    local q = self.data.queues[guid]
    if q and #q.entries == 0 then self.data.queues[guid] = nil end
end

function Queue:Add(guid, recipeID, crafts, now)
    local q = self.data.queues[guid]
    if not q then
        q = { created = now, entries = {} }
        self.data.queues[guid] = q
    end
    local _, e = find(q, recipeID)
    if e then
        e.remaining = e.remaining + crafts
    else
        q.entries[#q.entries + 1] = { recipeID = recipeID, remaining = crafts }
    end
    prune(self, guid)
end

function Queue:Set(guid, recipeID, crafts)
    local q = self.data.queues[guid]
    if not q then return end
    local i, e = find(q, recipeID)
    if not i then return end
    if crafts <= 0 then table.remove(q.entries, i) else e.remaining = crafts end
    prune(self, guid)
end

function Queue:Remove(guid, recipeID)
    self:Set(guid, recipeID, 0)
end

function Queue:Crafted(guid, recipeID, n)
    local q = self.data.queues[guid]
    if not q then return end
    local _, e = find(q, recipeID)
    if e then self:Set(guid, recipeID, e.remaining - n) end
end

function Queue:Entries(guid)
    local q = self.data.queues[guid]
    return q and q.entries or {}
end

-- { { owner = guid, created = t, entries = ... }, ... }, oldest first, ties by guid. With a
-- group, only the queues of characters whose chars[guid].group is that group (the saved
-- data is account-wide: other realms and factions can't share stock).
function Queue:All(group, chars)
    local list = {}
    for guid, q in pairs(self.data.queues) do
        local c = chars and chars[guid]
        if not group or (c and c.group == group) then
            list[#list + 1] = { owner = guid, created = q.created, entries = q.entries }
        end
    end
    table.sort(list, function(a, b)
        if a.created ~= b.created then return a.created < b.created end
        return a.owner < b.owner
    end)
    return list
end

-- Without a viewer, the account value.
function Queue:IsUsable(guid, viewer)
    local o = self:Override(viewer, guid)
    if o ~= nil then return o end
    return self.data.optOut[guid] ~= true
end

function Queue:Override(viewer, guid)
    local t = viewer and self.data.overrides[viewer]
    if t then return t[guid] end
end

-- value nil clears the override.
function Queue:SetOverride(viewer, guid, value)
    local all = self.data.overrides
    local t = all[viewer]
    if value == nil then
        if not t then return end
        t[guid] = nil
        if next(t) == nil then all[viewer] = nil end
        return
    end
    if not t then t = {}; all[viewer] = t end
    t[guid] = value
end

function Queue:SetUsable(guid, on)
    self.data.optOut[guid] = (not on) and true or nil
end

function Queue:ForgetChar(guid)
    self.data.queues[guid] = nil
    self.data.optOut[guid] = nil
    self.data.overrides[guid] = nil
    for viewer in pairs(self.data.overrides) do self:SetOverride(viewer, guid, nil) end
end
