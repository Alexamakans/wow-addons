-- The list-sharing protocol (design spec, "Protocol"): hellos, queries, full lists in
-- chunks, single changes and sightings, over Transport's guild and Battle.net channels.
local _, ns = ...
local Sync = {}
ns.Sync = Sync

local Store, Codec, Transport = ns.Store, ns.Codec, ns.Transport

local MAX_CHUNKS = Codec.MAX_CHUNKS
local CHUNK_TIMEOUT = 30   -- seconds after a partial set's last chunk
local FULL_RESEND = 60     -- seconds between full lists per channel+target+rev, after sending
local SEND_RATE = 1        -- messages/s the transport sends per target once its burst is used
local SIGHT_INTERVAL = 180 -- seconds between sightings of one name
local REANSWER = 300       -- seconds before an owner's hello is answered again (a relog)
local GUILD_HELLO_GAP = 20 -- a guild hello this recent already serves every listener

local answered = {}   -- owner -> GetTime() we last answered their hello
local lastGuildHello  -- GetTime() of our last hello queued to the guild (nil: none yet)
local guildReplyPending = false
local pendingQ = {}   -- owner -> { rev }: a guild Q waiting out its random delay
local fullSent = {}   -- channel:target:rev -> GetTime() the last full list should be sent by
local chunkSets = {}  -- owner#rev -> { n, got, count, last }
local sightSent = {}  -- name key -> GetTime()
local lastTargets = {}
local started = false

local function viaOf(channel)
    if channel == "GUILD" then return { guild = true } end
    return { bnet = true }
end

local function bnetAll(msg, priority, expiresAt)
    for _, id in ipairs(Transport:BNetTargets()) do
        Transport:Send("BNET", id, msg, priority, expiresAt)
    end
end

local function broadcast(msg, priority, expiresAt)
    if IsInGuild() then Transport:Send("GUILD", nil, msg, priority, expiresAt) end
    bnetAll(msg, priority, expiresAt)
end

local function hello()
    return Codec.Hello(Store:Owner(), Store:Rev(), ns.PlayerFullName())
end

local function guildHelloRecent()
    return lastGuildHello ~= nil and GetTime() - lastGuildHello < GUILD_HELLO_GAP
end

local function sendGuildHello()
    lastGuildHello = GetTime()
    Transport:Send("GUILD", nil, hello(), "high")
end

-- Answer an owner's hello with ours, after a random delay, once per REANSWER.
-- Guild answers are broadcasts, so they coalesce: one pending at a time, and none
-- when we sent one to the guild a moment ago (everyone heard that one).
local function answerHello(owner, channel, target)
    local now = GetTime()
    if answered[owner] and now - answered[owner] < REANSWER then return end
    answered[owner] = now
    if channel ~= "GUILD" then
        C_Timer.After(math.random(1, 5), function()
            Transport:Send(channel, target, hello(), "high")
        end)
        return
    end
    if guildReplyPending or guildHelloRecent() then return end
    guildReplyPending = true
    C_Timer.After(math.random(1, 5), function()
        guildReplyPending = false
        if not guildHelloRecent() then sendGuildHello() end
    end)
end

-- Ask owner for its full list: at once through Battle.net; on the guild after a
-- random delay, unless someone else's Q or that owner's F at rev is heard first.
local function query(owner, rev, channel, target)
    if channel ~= "GUILD" then
        Transport:Send(channel, target, Codec.Query(owner), "high")
        return
    end
    local p = pendingQ[owner]
    if p then
        p.rev = math.max(p.rev, rev)
        return
    end
    p = { rev = rev }
    pendingQ[owner] = p
    C_Timer.After(math.random(1, 3), function()
        if pendingQ[owner] ~= p then return end
        pendingQ[owner] = nil
        Transport:Send("GUILD", nil, Codec.Query(owner), "high")
    end)
end

local function sendFull(channel, target)
    local rev = Store:Rev()
    local key = channel .. ":" .. tostring(target) .. ":" .. rev
    local now = GetTime()
    if fullSent[key] and now - fullSent[key] < FULL_RESEND then return end
    local chunks = Codec.Full(Store:Owner(), rev, Store:Own())
    -- Counted from when the last chunk should have gone, so a long list isn't
    -- queued again while it's still sending.
    fullSent[key] = now + #chunks / SEND_RATE
    for _, chunk in ipairs(chunks) do
        Transport:Send(channel, target, chunk, "low")
    end
end

local function onChunk(d, via)
    if not (d.i >= 1 and d.i <= d.n and d.n <= MAX_CHUNKS) then return end
    local s = Store:Source(d.owner)
    if s and s.rev >= d.rev then return end
    local key = d.owner .. "#" .. d.rev
    local set = chunkSets[key]
    if not set then
        set = { n = d.n, got = {}, count = 0 }
        chunkSets[key] = set
    elseif set.n ~= d.n then
        return
    end
    if not set.got[d.i] then
        set.got[d.i] = d.entries
        set.count = set.count + 1
    end
    set.last = GetTime()
    if set.count == set.n then
        chunkSets[key] = nil
        local all = {}
        for i = 1, set.n do
            for _, e in ipairs(set.got[i]) do all[#all + 1] = e end
        end
        Store:SetSource(d.owner, nil, d.rev, all, via)
        return
    end
    C_Timer.After(CHUNK_TIMEOUT, function()
        if chunkSets[key] == set and GetTime() - set.last >= CHUNK_TIMEOUT - 0.01 then
            chunkSets[key] = nil
        end
    end)
end

local function onDelta(d, channel, target)
    local s = Store:Source(d.owner)
    local ok
    if d.type == "A" then
        ok = Store:ApplyDelta(d.owner, d.rev, "A", d.entry)
    else
        ok = Store:ApplyDelta(d.owner, d.rev, "D", d.name)
    end
    -- A stale or repeated change (rev not above ours) needs nothing.
    if not ok and d.rev > s.rev then query(d.owner, d.rev, channel, target) end
end

-- One received message. channel: "GUILD" or "BNET"; target: where replies go.
function Sync:Handle(msg, channel, target)
    local d = Codec.Decode(msg)
    if not d then return end
    local own = Store:Owner()
    if d.type == "Q" then
        if d.owner == own then
            sendFull(channel, target)
        elseif channel == "GUILD" then
            pendingQ[d.owner] = nil -- someone else asked; their answer reaches us too
        end
        return
    end
    if d.owner == own then return end
    local via = viaOf(channel)
    local known = Store:Source(d.owner)
    Store:Touch(d.owner, d.type == "H" and d.label or nil, via)
    if d.type == "H" then
        -- A rev below ours: the owner lost changes (crash, restored saved
        -- variables). Their list is the truth, so take the next one at any rev.
        if known and d.rev < known.rev then Store:Rewind(d.owner) end
        if not known or known.rev < d.rev then query(d.owner, d.rev, channel, target) end
        answerHello(d.owner, channel, target)
    elseif d.type == "F" then
        local p = pendingQ[d.owner]
        if channel == "GUILD" and p and d.rev >= p.rev then pendingQ[d.owner] = nil end
        onChunk(d, via)
    elseif d.type == "A" or d.type == "D" then
        onDelta(d, channel, target)
    elseif d.type == "S" then
        d.sighting.by = Store:Source(d.owner).label
        Store:RecordSighting(d.name, d.sighting)
    end
end

-- Tell everyone we saw a listed player; at most once per name per SIGHT_INTERVAL.
function Sync:ShareSighting(name, sighting)
    local key = Store.Key(name)
    if not key or not sighting then return false end
    local now = GetTime()
    if sightSent[key] and now - sightSent[key] < SIGHT_INTERVAL then return false end
    sightSent[key] = now
    broadcast(Codec.Sight(Store:Owner(), Store.Normalize(name), sighting), "high", now + SIGHT_INTERVAL)
    return true
end

local function targetSet()
    local set = {}
    for _, id in ipairs(Transport:BNetTargets()) do set[id] = true end
    return set
end

-- Login hellos, once our name (the hello's label) is known. The guild one may
-- also come later: IsInGuild() can be false at login until the guild loads.
local named = false
local function sayHello()
    if not ns.PlayerFullName() then
        C_Timer.After(1, sayHello)
        return
    end
    named = true
    if IsInGuild() then sendGuildHello() end
    bnetAll(hello(), "high")
end

ns.On("PLAYER_GUILD_UPDATE", function()
    if named and lastGuildHello == nil and IsInGuild() then sendGuildHello() end
end)

function Sync:Start()
    if started then return end
    started = true
    Transport:OnReceive(function(msg, channel, target) Sync:Handle(msg, channel, target) end)
    Transport:Start()
    Store:OnChange(function(kind, arg)
        if kind == "add" then
            broadcast(Codec.Add(Store:Owner(), Store:Rev(), arg), "high")
        elseif kind == "del" then
            broadcast(Codec.Del(Store:Owner(), Store:Rev(), arg), "high")
        end
    end)
    sayHello()
    lastTargets = targetSet()
    -- A friend who just came online in Forever gets our hello.
    ns.On("BN_FRIEND_INFO_CHANGED", function()
        local now = targetSet()
        for id in pairs(now) do
            if not lastTargets[id] then Transport:Send("BNET", id, hello(), "high") end
        end
        lastTargets = now
    end)
end

ns.On("PLAYER_LOGIN", function() Sync:Start() end)
