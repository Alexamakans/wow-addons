-- The saved lists: our own tags, the last copy of each source's list, the
-- overlay (what we switched off), and the latest sighting per name.
-- KillOnSightDB.groups[ns.Group()] = { owner, rev, list, sources, overlay, sightings },
-- keyed by lower-cased full name ("ana smith"); Store.Key makes the key. One list per
-- ruleset and faction: Forever's rulesets are separate worlds, so an enemy on one is
-- nobody on another, and a list shared by a guildmate is about their world.
-- Before version 16 there was one flat list; the first character to log in after the
-- update adopts it (owner and rev too, so peers keep syncing) and an untouched copy
-- stays in KillOnSightDB.legacy for Store:ImportLegacy.
local _, ns = ...
local Store = {}
ns.Store = Store

local db
local listeners = {}

local function fire(...)
    for _, fn in ipairs(listeners) do fn(...) end
end

-- fn(kind, ...): "add"(entry), "del"(name), "sources", "overlay", "sighting"(name).
function Store:OnChange(fn)
    listeners[#listeners + 1] = fn
end

-- Longest name in bytes: keeps every addon message within 255 bytes even with a
-- full reason (Codec.REASON_MAX). The window's name box allows 48 characters.
Store.NAME_MAX = 72

-- Trimmed, inner whitespace collapsed; nil unless two or more words and at most
-- NAME_MAX bytes.
function Store.Normalize(name)
    if type(name) ~= "string" then return nil end
    name = name:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if not name:find(" ", 1, true) or #name > Store.NAME_MAX then return nil end
    return name
end

function Store.Key(name)
    name = Store.Normalize(name)
    return name and name:lower()
end

local function copyEntry(e)
    return { name = e.name, reason = e.reason, added = e.added, level = e.level, class = e.class, race = e.race }
end

local LIST_FIELDS = { "owner", "rev", "list", "sources", "overlay", "sightings" }

local function newOwner()
    local id = ""
    for _ = 1, 8 do id = id .. ("%x"):format(math.random(0, 15)) end
    return id
end

local function fill(g)
    g.owner = g.owner or newOwner()
    g.rev = g.rev or 0
    g.list = g.list or {}
    g.sources = g.sources or {}
    g.overlay = g.overlay or {}
    g.sightings = g.sightings or {}
    return g
end

local function deepCopy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = deepCopy(v) end
    return out
end

-- Pre-group saves: move the flat fields to .legacy (kept until removed by hand).
local function liftLegacy(root)
    if root.groups then return end
    root.groups = {}
    if root.list or root.sources or root.owner then
        local legacy = {}
        for _, f in ipairs(LIST_FIELDS) do legacy[f], root[f] = root[f], nil end
        root.legacy = legacy
    end
end

-- Points db at the logged-in character's group, creating it (from the legacy list
-- if nobody adopted that yet). Until the group is known, db is a scratch list.
local current
function Store:Select()
    local root = KillOnSightDB
    local group = ns.Group()
    if not root or not group or group == current then return end
    local g = root.groups[group]
    if not g then
        if root.legacy and not root.legacyAdoptedBy then
            g = deepCopy(root.legacy)
            root.legacyAdoptedBy = group
        else
            g = {}
        end
        root.groups[group] = g
    end
    current, db = group, fill(g)
    fire("sources")
end

function Store:Group() return current end

ns.OnLoaded(function()
    KillOnSightDB = KillOnSightDB or {}
    liftLegacy(KillOnSightDB)
    db = fill({})
    Store:Select()
end)
-- Store.lua loads before Sync.lua, so this runs before Sync:Start's login handler.
ns.On("PLAYER_LOGIN", function() Store:Select() end)
ns.On("PLAYER_ENTERING_WORLD", function() Store:Select() end)

-- Copies the pre-update list into this group's own list and sightings (keeps what
-- is already here). Lists shared by others aren't copied: they re-share their own.
-- Returns how many tags were added.
function Store:ImportLegacy()
    local legacy = KillOnSightDB and KillOnSightDB.legacy
    if not legacy or not legacy.list then return 0 end
    local n = 0
    for key, e in pairs(legacy.list) do
        if not db.list[key] then
            db.list[key] = copyEntry(e)
            n = n + 1
        end
    end
    for key, sg in pairs(legacy.sightings or {}) do
        local old = db.sightings[key]
        if db.list[key] and not (old and old.time >= sg.time) then db.sightings[key] = deepCopy(sg) end
    end
    if n > 0 then
        db.rev = db.rev + 1
        fire("sources")
    end
    return n
end

function Store:Owner() return db.owner end
function Store:Rev() return db.rev end

-- Drops sightings of names that are on no list any more.
local function prune()
    for key in pairs(db.sightings) do
        if not Store:OnList(key) then db.sightings[key] = nil end
    end
end

-- Own list ---------------------------------------------------------------------

-- Adds or updates a tag. info: { level, class, race } or nil. Returns the entry.
function Store:Tag(name, reason, info)
    local display, key = Store.Normalize(name), Store.Key(name)
    if not key then return nil end
    local e = db.list[key]
    if e then
        e.reason = reason
        if info then e.level, e.class, e.race = info.level, info.class, info.race end
    else
        e = { name = display, reason = reason, added = GetServerTime() }
        if info then e.level, e.class, e.race = info.level, info.class, info.race end
        db.list[key] = e
    end
    db.rev = db.rev + 1
    fire("add", e)
    return e
end

function Store:Untag(name)
    local key = Store.Key(name)
    local e = key and db.list[key]
    if not e then return false end
    db.list[key] = nil
    db.rev = db.rev + 1
    prune()
    fire("del", e.name)
    return true
end

local function byName(a, b)
    local x, y = a.name:lower(), b.name:lower()
    if x ~= y then return x < y end
    return a.name < b.name
end

function Store:Own()
    local out = {}
    for _, e in pairs(db.list) do out[#out + 1] = e end
    table.sort(out, byName)
    return out
end

function Store:OwnEntry(name)
    local key = Store.Key(name)
    return key and db.list[key] or nil
end

-- Sources ----------------------------------------------------------------------

local function mergeVia(s, via)
    if not via then return end
    s.via = s.via or {}
    if via.guild ~= nil then s.via.guild = via.guild end
    if via.bnet ~= nil then s.via.bnet = via.bnet end
end

-- Replaces a source's list. entries is an array of entries.
function Store:SetSource(owner, label, rev, entries, via)
    local s = db.sources[owner] or { via = {} }
    db.sources[owner] = s
    s.label, s.rev, s.lastSeen = label or s.label, rev, GetServerTime()
    s.list = {}
    for _, e in ipairs(entries or {}) do
        local key = Store.Key(e.name)
        if key then s.list[key] = copyEntry(e) end
    end
    mergeVia(s, via)
    prune()
    fire("sources")
end

-- One change from a source; applied only when rev is the stored rev + 1.
function Store:ApplyDelta(owner, rev, op, entryOrName)
    local s = db.sources[owner]
    if not s or rev ~= s.rev + 1 then return false end
    if op == "A" and type(entryOrName) == "table" then
        local key = Store.Key(entryOrName.name)
        if not key then return false end
        s.list[key] = copyEntry(entryOrName)
    elseif op == "D" then
        local key = Store.Key(entryOrName)
        if not key then return false end
        s.list[key] = nil
    else
        return false
    end
    s.rev, s.lastSeen = rev, GetServerTime()
    if op == "D" then prune() end
    fire("sources")
    return true
end

-- Notes that we heard from owner; makes an empty source (rev 0) when new.
function Store:Touch(owner, label, via)
    local s = db.sources[owner]
    if not s then
        s = { rev = 0, list = {}, via = {} }
        db.sources[owner] = s
    end
    s.lastSeen = GetServerTime()
    s.label = label or s.label
    mergeVia(s, via)
    fire("sources")
end

function Store:Source(owner) return db.sources[owner] end

-- The owner's rev went backwards (lost saved variables): forget our rev so the
-- next full list, whatever its rev, replaces the stored one. The list stays
-- until then.
function Store:Rewind(owner)
    local s = db.sources[owner]
    if s then s.rev = -1 end
end

function Store:Sources()
    local out = {}
    for owner, s in pairs(db.sources) do
        local row = { owner = owner }
        for k, v in pairs(s) do row[k] = v end
        out[#out + 1] = row
    end
    table.sort(out, function(a, b)
        local x, y = (a.label or ""):lower(), (b.label or ""):lower()
        if x ~= y then return x < y end
        return a.owner < b.owner
    end)
    return out
end

function Store:Forget(owner)
    db.sources[owner] = nil
    db.overlay[owner] = nil
    prune()
    fire("sources")
end

-- Overlay ----------------------------------------------------------------------

local function tidy(owner)
    local o = db.overlay[owner]
    if o and not o.off and not next(o.entriesOff or {}) then db.overlay[owner] = nil end
end

function Store:SetSourceOff(owner, off)
    local o = db.overlay[owner] or { entriesOff = {} }
    o.off = off and true or nil
    db.overlay[owner] = o
    tidy(owner)
    fire("overlay")
end

function Store:SetEntryOff(owner, key, off)
    local o = db.overlay[owner] or { entriesOff = {} }
    o.entriesOff = o.entriesOff or {}
    o.entriesOff[key] = off and true or nil
    db.overlay[owner] = o
    tidy(owner)
    fire("overlay")
end

function Store:IsSourceOff(owner)
    local o = db.overlay[owner]
    return o ~= nil and o.off == true
end

function Store:IsEntryOff(owner, key)
    local o = db.overlay[owner]
    return o ~= nil and o.entriesOff ~= nil and o.entriesOff[key] == true
end

-- Matching ---------------------------------------------------------------------

-- Own entry first, then enabled sources with the entry enabled; nil when none.
function Store:Match(name)
    local key = Store.Key(name)
    if not key then return nil end
    local out = {}
    if db.list[key] then out[1] = { label = nil, entry = db.list[key] } end
    for _, s in ipairs(self:Sources()) do
        local e = s.list[key]
        if e and not self:IsSourceOff(s.owner) and not self:IsEntryOff(s.owner, key) then
            out[#out + 1] = { owner = s.owner, label = s.label, entry = e }
        end
    end
    return #out > 0 and out or nil
end

-- On any stored list, enabled or not.
function Store:OnList(name)
    local key = Store.Key(name)
    if not key then return false end
    if db.list[key] then return true end
    for _, s in pairs(db.sources) do
        if s.list[key] then return true end
    end
    return false
end

-- Sightings --------------------------------------------------------------------

-- sighting: { time, zone, by, level, class, race }. Kept if the name is on a
-- list and this is newer than the stored one.
function Store:RecordSighting(name, sighting)
    local key = Store.Key(name)
    if not key or not sighting or not sighting.time or not self:OnList(key) then return false end
    local old = db.sightings[key]
    if old and old.time >= sighting.time then return false end
    db.sightings[key] = sighting
    fire("sighting", Store.Normalize(name))
    return true
end

function Store:Sighting(name)
    local key = Store.Key(name)
    return key and db.sightings[key] or nil
end

-- level, class, race: the latest sighting's non-nil fields, else the newest entry's.
function Store:Info(name)
    local key = Store.Key(name)
    if not key then return nil end
    local best = db.list[key]
    for _, s in pairs(db.sources) do
        local e = s.list[key]
        if e and (not best or (e.added or 0) > (best.added or 0)) then best = e end
    end
    local sg = db.sightings[key] or {}
    best = best or {}
    local function pick(a, b) if a ~= nil then return a end return b end
    return pick(sg.level, best.level), pick(sg.class, best.class), pick(sg.race, best.race)
end
