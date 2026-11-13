-- Store: every character's items per location (bags, bank, mail, equipped), plus an
-- in-memory item index for fast lookups. Pure Lua: touches no WoW globals.
-- data = { version, chars = { [guid] = record }, items = { [itemID] = info } } is the
-- saved table and is mutated in place. The index is rebuilt on load and never saved.
local _, ns = ...

local Store = {}
Store.__index = Store
ns.Store = Store

function Store.RealmID(guid)
    local id = type(guid) == "string" and guid:match("^Player%-(%d+)%-")
    return id and tonumber(id) or nil
end

local function groupKey(rec)
    if rec and rec.realmID and rec.faction then return rec.realmID .. "-" .. rec.faction end
end

function Store.New(data)
    data.version = data.version or 1
    data.chars = data.chars or {}
    data.items = data.items or {}
    local self = setmetatable({ data = data, index = {}, listeners = {} }, Store)
    for guid, rec in pairs(data.chars) do
        rec.loc = rec.loc or {}
        for loc, entry in pairs(rec.loc) do
            entry.items = entry.items or {}
            for id, count in pairs(entry.items) do self:_index(id, guid, loc, count) end
        end
    end
    for id in pairs(data.items) do
        if not self.index[id] then data.items[id] = nil end
    end
    return self
end

-- Index: index[itemID][guid][loc] = count, with empty tables pruned.
function Store:_index(id, guid, loc, count)
    local byChar = self.index[id]
    if count and count > 0 then
        if not byChar then byChar = {}; self.index[id] = byChar end
        local byLoc = byChar[guid]
        if not byLoc then byLoc = {}; byChar[guid] = byLoc end
        byLoc[loc] = count
    elseif byChar then
        local byLoc = byChar[guid]
        if byLoc then
            byLoc[loc] = nil
            if next(byLoc) == nil then byChar[guid] = nil end
        end
        if next(byChar) == nil then self.index[id] = nil end
    end
end

function Store:_changed()
    for _, fn in ipairs(self.listeners) do fn() end
end

function Store:OnChange(fn)
    self.listeners[#self.listeners + 1] = fn
end

function Store:UpdateCharacter(guid, info)
    local rec = self.data.chars[guid]
    if not rec then
        rec = { loc = {} }
        self.data.chars[guid] = rec
    end
    rec.realmID = Store.RealmID(guid)
    for _, key in ipairs({ "name", "surname", "realmName", "faction", "class" }) do
        if info and info[key] ~= nil then rec[key] = info[key] end
    end
    self:_changed()
end

function Store:Char(guid)
    return self.data.chars[guid]
end

function Store:GroupOf(guid)
    return groupKey(self.data.chars[guid])
end

local function copyPositive(items)
    local out = {}
    for id, count in pairs(items or {}) do
        if count > 0 then out[id] = count end
    end
    return out
end

-- bound (optional): how many of each item are soulbound, a subset of items.
function Store:SetLocation(guid, loc, items, now, bound)
    local rec = self.data.chars[guid]
    if not rec then return end
    local old = rec.loc[loc]
    if old then
        for id in pairs(old.items) do self:_index(id, guid, loc, nil) end
    end
    local new = copyPositive(items)
    bound = copyPositive(bound)
    rec.loc[loc] = { items = new, time = now, bound = next(bound) and bound or nil }
    for id, count in pairs(new) do self:_index(id, guid, loc, count) end
    self:_changed()
end

function Store:AddToLocation(guid, loc, items, now)
    local rec = self.data.chars[guid]
    if not rec then return end
    local entry = rec.loc[loc]
    if not entry then
        entry = { items = {} }
        rec.loc[loc] = entry
    end
    for id, count in pairs(items or {}) do
        if count > 0 then
            local total = (entry.items[id] or 0) + count
            entry.items[id] = total
            self:_index(id, guid, loc, total)
        end
    end
    if not entry.time then entry.time = now end
    self:_changed()
end

function Store:SetGold(guid, copper)
    local rec = self.data.chars[guid]
    if not rec then return end
    rec.gold = copper
    self:_changed()
end

function Store:Forget(guid)
    local rec = self.data.chars[guid]
    if not rec then return end
    for loc, entry in pairs(rec.loc) do
        for id in pairs(entry.items) do self:_index(id, guid, loc, nil) end
    end
    self.data.chars[guid] = nil
    self:_changed()
end

-- First name plus surname, as shown everywhere.
local function fullName(rec)
    return rec and ns.FullName(rec.name, rec.surname)
end

local function sortedByName(self, guids)
    local chars = self.data.chars
    table.sort(guids, function(a, b)
        local na, nb = (fullName(chars[a]) or ""):lower(), (fullName(chars[b]) or ""):lower()
        if na ~= nb then return na < nb end
        return a < b
    end)
    return guids
end

function Store:Characters(group)
    local out = {}
    for guid, rec in pairs(self.data.chars) do
        if groupKey(rec) == group then out[#out + 1] = guid end
    end
    return sortedByName(self, out)
end

function Store:AllCharacters()
    local out = {}
    for guid in pairs(self.data.chars) do out[#out + 1] = guid end
    return sortedByName(self, out)
end

function Store:FindByName(name, group)
    if type(name) ~= "string" then return nil end
    local want = (name:match("^([^-]*)") or name):lower()
    local firstMatch, firstCount
    for guid, rec in pairs(self.data.chars) do
        if groupKey(rec) == group and rec.name then
            local full = fullName(rec):lower()
            if full == want then return guid end
            if rec.name:lower() == want then
                firstMatch, firstCount = guid, (firstCount or 0) + 1
            end
        end
    end
    -- A first name alone only counts when it is unambiguous.
    if firstCount == 1 then return firstMatch end
end

-- opts.hideBoundOf = guid: other characters' soulbound copies are left out, and a character
-- left with none is not listed.
function Store:Count(itemID, group, opts)
    local me = opts and opts.hideBoundOf
    local total, entries = 0, {}
    for guid, byLoc in pairs(self.index[itemID] or {}) do
        local rec = self.data.chars[guid]
        if groupKey(rec) == group then
            local entry = { guid = guid, name = fullName(rec), total = 0 }
            for loc, count in pairs(byLoc) do
                if me and guid ~= me then
                    local bound = rec.loc[loc] and rec.loc[loc].bound
                    count = count - (bound and bound[itemID] or 0)
                end
                if count > 0 then
                    entry[loc] = count
                    entry.total = entry.total + count
                end
            end
            if entry.total > 0 then
                total = total + entry.total
                entries[#entries + 1] = entry
            end
        end
    end
    table.sort(entries, function(a, b)
        local na, nb = (a.name or ""):lower(), (b.name or ""):lower()
        if na ~= nb then return na < nb end
        return a.guid < b.guid
    end)
    return total, entries
end

function Store:Owned(itemID, group, bagsOf)
    local owned = 0
    for guid, byLoc in pairs(self.index[itemID] or {}) do
        if groupKey(self.data.chars[guid]) == group then
            for loc, count in pairs(byLoc) do
                if loc ~= "equipped" and not (loc == "bags" and guid == bagsOf) then
                    owned = owned + count
                end
            end
        end
    end
    return owned
end

function Store:ItemIDs(group)
    local out = {}
    for id, byChar in pairs(self.index) do
        for guid in pairs(byChar) do
            if groupKey(self.data.chars[guid]) == group then
                out[#out + 1] = id
                break
            end
        end
    end
    table.sort(out)
    return out
end

function Store:SetItemInfo(itemID, info)
    local cur = self.data.items[itemID]
    if not cur then cur = {}; self.data.items[itemID] = cur end
    for _, key in ipairs({ "name", "quality", "icon", "link" }) do
        -- An empty name is a link read before the item loaded ("[]"): keep the known one.
        if info and info[key] ~= nil and not (key == "name" and info[key] == "") then cur[key] = info[key] end
    end
    self:_changed()
end

function Store:ItemInfo(itemID)
    return self.data.items[itemID]
end

function Store:Gold(group)
    local total, list = 0, {}
    for _, guid in ipairs(self:Characters(group)) do
        local rec = self.data.chars[guid]
        local gold = rec.gold or 0
        total = total + gold
        list[#list + 1] = { guid = guid, name = fullName(rec), gold = gold }
    end
    return total, list
end
