-- Queue: per-character craft queues and the "may be used for crafts" opt-out. Pure Lua:
-- touches no WoW globals; `now` is passed in.
local _, ns = ...

local Queue = {}
ns.Queue = Queue
Queue.__index = Queue

-- data.queues[guid] = { created = t, entries = { { recipeID, remaining }, ... } }
-- data.optOut[guid] = true
function Queue.New(data)
    data.queues = data.queues or {}
    data.optOut = data.optOut or {}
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

function Queue:IsUsable(guid)
    return self.data.optOut[guid] ~= true
end

function Queue:SetUsable(guid, on)
    self.data.optOut[guid] = (not on) and true or nil
end

function Queue:ForgetChar(guid)
    self.data.queues[guid] = nil
    self.data.optOut[guid] = nil
end
