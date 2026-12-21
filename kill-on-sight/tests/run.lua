-- luajit tests/run.lua (from kill-on-sight/): the store.
local realPrint = print
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; realPrint("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(got, want, msg)
    if got ~= want then
        error((msg and msg .. " " or "") .. "expected " .. tostring(want) .. ", got " .. tostring(got), 2)
    end
end

local ns, Store, now, onEvent
local realm, faction = 6951, "Horde"
local realRandom = math.random

local function setup(saved, extra)
    _G.print = function() end
    math.random = realRandom
    _G.KillOnSightSettings = nil
    _G.KillOnSightDB = saved
    _G.UnitGUID = function(unit) if unit == "player" then return "Player-" .. realm .. "-0001" end end
    _G.UnitFactionGroup = function() return faction end
    now = 1000
    _G.GetServerTime = function() return now end
    _G.C_Timer = { After = function() end }
    local errors = {}
    _G.geterrorhandler = function() return function(err) errors[#errors + 1] = err end end
    _G.CreateFrame = function()
        return { RegisterEvent = function() end, Hide = function() end, SetShown = function() end,
            SetScript = function(_, name, fn) if name == "OnEvent" then onEvent = fn end end }
    end
    ns = {}
    local files = { "Common", "Core", "Store", "Codec" }
    for _, f in ipairs(extra or {}) do files[#files + 1] = f end
    for _, file in ipairs(files) do
        assert(loadfile("KillOnSight/" .. file .. ".lua"))("KillOnSight", ns)
    end
    Store = ns.Store
    local raw = onEvent
    onEvent = function(...)
        raw(...)
        if #errors > 0 then error(errors[1], 0) end
    end
    onEvent(nil, "ADDON_LOADED", "KillOnSight")
end

test("typed names normalise and single words are rejected", function()
    setup()
    eq(Store.Key("  ana   smith "), "ana smith")
    eq(Store.Key("Ana"), nil)
    eq(Store.Key(nil), nil)
    eq(Store.Normalize(" ana  Smith"), "ana Smith")
    eq(Store.Normalize("   "), nil)
    eq(Store:Tag("Ana", "x"), nil)
    eq(Store:Rev(), 0, "rejected tag changes nothing")
end)

test("owner is made once", function()
    setup()
    local o = Store:Owner()
    eq(#o, 8); assert(o:match("^%x+$"))
    setup(KillOnSightDB)
    eq(Store:Owner(), o)
end)

test("one list per ruleset and faction; the old flat list is adopted once and kept", function()
    setup({ owner = "abcd1234", rev = 3, list = { ["ana smith"] = { name = "Ana Smith", added = 1 } },
        sources = {}, overlay = {}, sightings = { ["ana smith"] = { time = 5, zone = "Elwynn" } } })
    eq(Store:Group(), "6951-Horde")
    eq(Store:Owner(), "abcd1234", "keeps the owner so peers keep syncing")
    eq(Store:Rev(), 3)
    eq(Store:OnList("Ana Smith"), true)
    eq(KillOnSightDB.list, nil, "flat fields moved")
    eq(KillOnSightDB.legacy.list["ana smith"].name, "Ana Smith", "untouched copy kept")
    Store:Untag("Ana Smith")
    eq(KillOnSightDB.legacy.list["ana smith"].name, "Ana Smith", "copy independent of the group")

    faction = "Alliance"
    setup(KillOnSightDB)
    eq(Store:Group(), "6951-Alliance")
    eq(Store:OnList("Ana Smith"), false, "other faction starts empty")
    assert(Store:Owner() ~= "abcd1234", "own owner id")
    eq(Store:ImportLegacy(), 1)
    eq(Store:OnList("Ana Smith"), true)
    eq(Store:Sighting("Ana Smith").zone, "Elwynn")
    eq(Store:ImportLegacy(), 0, "already there")

    faction, realm = "Horde", 6842
    setup(KillOnSightDB)
    eq(Store:OnList("Ana Smith"), false, "other ruleset starts empty")
    realm = 6951
    setup(KillOnSightDB)
    eq(Store:OnList("Ana Smith"), false, "untag in the adopting group stuck")
end)

test("group unknown at load is picked at login", function()
    local saved = { groups = { ["6951-Horde"] = { list = { ["bo ek"] = { name = "Bo Ek", added = 1 } } } } }
    faction = nil
    setup(saved)
    eq(Store:OnList("Bo Ek"), false)
    faction = "Horde"
    onEvent(nil, "PLAYER_LOGIN")
    eq(Store:OnList("Bo Ek"), true)
end)

test("tag bumps rev and untag removes", function()
    setup()
    eq(Store:Rev(), 0)
    local e = Store:Tag("Ana Smith", "rude", { level = 20, class = "MAGE", race = "Human" })
    eq(e.name, "Ana Smith"); eq(e.reason, "rude"); eq(e.added, 1000); eq(e.level, 20)
    eq(Store:Rev(), 1)
    eq(#Store:Own(), 1)
    eq(Store:Untag("ANA smith"), true)
    eq(Store:Rev(), 2)
    eq(#Store:Own(), 0)
    eq(Store:Untag("Ana Smith"), false)
    eq(Store:Rev(), 2)
end)

test("retag updates reason", function()
    setup()
    Store:Tag("Ana Smith", "a")
    now = 2000
    local e = Store:Tag("ana smith", "b", { level = 5 })
    eq(Store:Rev(), 2)
    eq(#Store:Own(), 1)
    eq(e.reason, "b"); eq(e.level, 5)
    eq(Store:OwnEntry("Ana Smith").reason, "b")
end)

test("match lists own then sources and honours overlay", function()
    setup()
    Store:Tag("Ana Smith", "own")
    Store:SetSource("bbbb", "Bob", 1, { { name = "Ana Smith", reason = "his", added = 5 },
        { name = "Cy Jones", reason = "c", added = 6 } }, { guild = true })
    local m = Store:Match("ANA SMITH")
    eq(#m, 2); eq(m[1].owner, nil); eq(m[2].owner, "bbbb"); eq(m[2].label, "Bob")
    eq(m[1].entry.name, "Ana Smith")
    Store:SetEntryOff("bbbb", "ana smith", true)
    eq(#Store:Match("Ana Smith"), 1)
    eq(#Store:Match("Cy Jones"), 1)
    Store:SetSourceOff("bbbb", true)
    eq(Store:Match("Cy Jones"), nil)
    eq(Store:OnList("Cy Jones"), true)
    eq(Store:IsSourceOff("bbbb"), true)
    eq(Store:IsEntryOff("bbbb", "ana smith"), true)
    Store:SetSourceOff("bbbb", false); Store:SetEntryOff("bbbb", "ana smith", false)
    eq(#Store:Match("Ana Smith"), 2)
    eq(Store:Match("Nobody Here"), nil)
end)

test("delta applies only in sequence", function()
    setup()
    Store:SetSource("bbbb", "Bob", 3, {})
    eq(Store:ApplyDelta("bbbb", 5, "A", { name = "Ana Smith", added = 1 }), false)
    eq(Store:ApplyDelta("bbbb", 4, "A", { name = "Ana Smith", added = 1 }), true)
    eq(Store:Source("bbbb").rev, 4)
    eq(#Store:Match("Ana Smith"), 1)
    eq(Store:ApplyDelta("bbbb", 5, "D", "ana smith"), true)
    eq(Store:Match("Ana Smith"), nil)
    eq(Store:ApplyDelta("zzzz", 1, "A", { name = "Ana Smith" }), false, "unknown owner")
end)

test("forget removes source and overlay", function()
    setup()
    Store:SetSource("bbbb", "Bob", 1, { { name = "Ana Smith", added = 1 } })
    Store:SetSourceOff("bbbb", true)
    Store:SetEntryOff("bbbb", "ana smith", true)
    Store:Forget("bbbb")
    eq(Store:Source("bbbb"), nil)
    eq(KillOnSightDB.groups["6951-Horde"].overlay.bbbb, nil)
    eq(Store:OnList("Ana Smith"), false)
    eq(#Store:Sources(), 0)
end)

test("sighting kept only for listed names and only if newer", function()
    setup()
    eq(Store:RecordSighting("Ana Smith", { time = 10, zone = "A" }), false)
    Store:Tag("Ana Smith")
    eq(Store:RecordSighting("ana smith", { time = 10, zone = "A" }), true)
    eq(Store:RecordSighting("Ana Smith", { time = 9, zone = "B" }), false)
    eq(Store:Sighting("Ana Smith").zone, "A")
    eq(Store:RecordSighting("Ana Smith", { time = 11, zone = "C" }), true)
    eq(Store:Sighting("Ana Smith").zone, "C")
end)

test("info prefers sighting and keeps -1", function()
    setup()
    Store:Tag("Ana Smith", nil, { level = 20, class = "MAGE", race = "Human" })
    local l, c, r = Store:Info("Ana Smith")
    eq(l, 20); eq(c, "MAGE"); eq(r, "Human")
    Store:RecordSighting("Ana Smith", { time = 5, level = -1 })
    l, c, r = Store:Info("Ana Smith")
    eq(l, -1); eq(c, "MAGE"); eq(r, "Human")
end)

test("sightings pruned when the name leaves every list", function()
    setup()
    Store:Tag("Ana Smith")
    Store:SetSource("bbbb", "Bob", 1, { { name = "Ana Smith", added = 1 }, { name = "Cy Jones", added = 1 } })
    Store:RecordSighting("Ana Smith", { time = 5 })
    Store:RecordSighting("Cy Jones", { time = 5 })
    Store:Untag("Ana Smith")
    assert(Store:Sighting("Ana Smith"), "still on Bob's list")
    Store:SetSource("bbbb", "Bob", 2, {})
    eq(Store:Sighting("Ana Smith"), nil)
    eq(Store:Sighting("Cy Jones"), nil)
    Store:SetSource("bbbb", "Bob", 3, { { name = "Dee Fox", added = 1 } })
    Store:RecordSighting("Dee Fox", { time = 5 })
    Store:ApplyDelta("bbbb", 4, "D", "Dee Fox")
    eq(Store:Sighting("Dee Fox"), nil)
    Store:SetSource("bbbb", "Bob", 5, { { name = "Dee Fox", added = 1 } })
    Store:RecordSighting("Dee Fox", { time = 5 })
    Store:Forget("bbbb")
    eq(Store:Sighting("Dee Fox"), nil)
end)

test("OnChange kinds", function()
    setup()
    local got = {}
    Store:OnChange(function(kind, a) got[#got + 1] = kind .. (type(a) == "table" and a.name or a or "") end)
    Store:Tag("Ana Smith")
    Store:RecordSighting("Ana Smith", { time = 1 })
    Store:SetSourceOff("bbbb", true)
    Store:Touch("bbbb", "Bob", { guild = true })
    Store:Untag("Ana Smith")
    eq(table.concat(got, ","), "addAna Smith,sightingAna Smith,overlay,sources,delAna Smith")
end)

test("round trip each message type", function()
    setup()
    local C = ns.Codec
    eq(C.PREFIX, "KOS1")
    local d = C.Decode(C.Hello("bbbb", 7, "Bob"))
    eq(d.type, "H"); eq(d.owner, "bbbb"); eq(d.rev, 7); eq(d.label, "Bob")
    d = C.Decode(C.Query("bbbb")); eq(d.type, "Q"); eq(d.owner, "bbbb")
    local e = { name = "Ana Smith", reason = "ganked me", added = 55, level = -1, class = "MAGE", race = "Human" }
    d = C.Decode(C.Add("bbbb", 8, e))
    eq(d.type, "A"); eq(d.rev, 8); eq(d.entry.name, "Ana Smith"); eq(d.entry.added, 55)
    eq(d.entry.level, -1); eq(d.entry.class, "MAGE"); eq(d.entry.race, "Human"); eq(d.entry.reason, "ganked me")
    d = C.Decode(C.Add("bbbb", 9, { name = "Dee Fox", added = 3 }))
    eq(d.entry.level, nil); eq(d.entry.class, nil); eq(d.entry.reason, nil)
    d = C.Decode(C.Del("bbbb", 10, "Ana Smith")); eq(d.type, "D"); eq(d.rev, 10); eq(d.name, "Ana Smith")
    d = C.Decode(C.Sight("bbbb", "Ana Smith", { time = 99, zone = "Elwynn Forest", level = 12, class = "MAGE", race = "Human", by = "x" }))
    eq(d.type, "S"); eq(d.name, "Ana Smith"); eq(d.sighting.time, 99); eq(d.sighting.zone, "Elwynn Forest")
    eq(d.sighting.level, 12); eq(d.sighting.class, "MAGE"); eq(d.sighting.by, nil)
    local chunks = C.Full("bbbb", 4, { e, { name = "Dee Fox", added = 3 } })
    eq(#chunks, 1)
    d = C.Decode(chunks[1])
    eq(d.type, "F"); eq(d.rev, 4); eq(d.i, 1); eq(d.n, 1); eq(#d.entries, 2); eq(d.entries[2].name, "Dee Fox")
end)

test("separators are stripped", function()
    setup()
    local C = ns.Codec
    eq(C.Clean("a|b~c;d\ne\rf"), "abcdef")
    local d = C.Decode(C.Add("bbbb", 1, { name = "A|na Smith", added = 1, reason = "a|b~c;d\ne" }))
    eq(d.entry.reason, "abcde"); eq(d.entry.name, "Ana Smith")
end)

test("long utf-8 reason is capped on a character boundary", function()
    setup()
    local C = ns.Codec
    local r = C.CapReason(("\195\169"):rep(150))
    eq(#r, 100)
    local r2 = C.CapReason("a" .. ("\195\169"):rep(150))
    eq(#r2, 99)
end)

test("every message fits 255 bytes", function()
    setup()
    local C = ns.Codec
    local name = ("N"):rep(35) .. " " .. ("S"):rep(36) -- the longest name the store accepts
    eq(Store.Normalize(name), name)
    local e = { name = name, added = 1700000000, level = 60, class = "DEATHKNIGHT", race = "HighmountainTauren", reason = ("\195\169"):rep(150) }
    assert(#C.Add("abcd", 123456, e) <= 255)
    assert(#C.Sight("abcd", name, { time = 1700000000, zone = ("\195\169"):rep(100), level = 60, class = "DEATHKNIGHT", race = "Scourge" }) <= 255)
    local list = {}
    for i = 1, 40 do list[i] = e end
    local chunks = C.Full("abcd", 123456, list)
    local total = 0
    for _, c in ipairs(chunks) do
        assert(#c <= 255, #c)
        total = total + #C.Decode(c).entries
    end
    eq(total, 40)
    eq(C.Decode(chunks[#chunks]).i, #chunks); eq(C.Decode(chunks[1]).n, #chunks)
    for i = 1, 400 do list[i] = { name = name, added = i, reason = "x" } end
    chunks = C.Full("abcd", 123456, list)
    assert(#chunks <= C.MAX_CHUNKS, #chunks)
    local last = C.Decode(chunks[1]).entries[1]
    eq(last.added, 400, "newest kept"); eq(last.reason, nil, "reasons dropped first")
end)

test("names longer than 72 bytes are rejected", function()
    setup()
    eq(Store.Normalize(("a"):rep(40) .. " " .. ("b"):rep(40)), nil)
    eq(Store:Tag(("a"):rep(40) .. " " .. ("b"):rep(40), "x"), nil)
    eq(Store:Rev(), 0)
end)

test("empty list is one chunk", function()
    setup()
    local chunks = ns.Codec.Full("bbbb", 2, {})
    eq(#chunks, 1)
    local d = ns.Codec.Decode(chunks[1])
    eq(d.n, 1); eq(#d.entries, 0)
end)

test("malformed messages decode to nil", function()
    setup()
    eq(ns.Codec.Decode("X|1"), nil)
    eq(ns.Codec.Decode("A|o|notnum|n"), nil)
    eq(ns.Codec.Decode(""), nil)
    eq(ns.Codec.Decode(nil), nil)
    eq(ns.Codec.Decode("H|o|x|Bob"), nil)
end)


-- Sync and transport ------------------------------------------------------------

-- A client with a clock (GetTime), C_Timer.After timers run by advance(), a guild,
-- Battle.net friends, and every sent message recorded.
local clock, timers, lockdown, results, out, friends
local OWN = "aaaaaaaa"

local function advance(dt)
    clock = clock + dt
    while true do
        local best
        for i, t in ipairs(timers) do
            if t.at <= clock + 1e-9 and (not best or t.at < timers[best].at) then best = i end
        end
        if not best then break end
        local t = table.remove(timers, best)
        t.fn()
    end
end

local function syncSetup(opts)
    opts = opts or {}
    setup({ owner = OWN }, { "Transport", "Sync" })
    clock, timers, lockdown, results, out = 0, {}, false, {}, {}
    friends = opts.friends or {
        { gameAccountInfo = { gameAccountID = 42, isOnline = true, clientProgram = "WoW", wowProjectID = 99 } },
        { gameAccountInfo = { gameAccountID = 43, isOnline = true, clientProgram = "WoW", wowProjectID = 2 } },
        { gameAccountInfo = { gameAccountID = 44, isOnline = false, clientProgram = "WoW", wowProjectID = 99 } },
    }
    math.random = function(a) return a end
    _G.GetTime = function() return clock end
    _G.C_Timer = {
        After = function(d, fn) timers[#timers + 1] = { at = clock + d, fn = fn } end,
        NewTicker = function() end,
    }
    local function deliver(channel, target, msg)
        local r = table.remove(results, 1) or 0
        if r == 0 then out[#out + 1] = { channel = channel, target = target, msg = msg } end
        return r
    end
    _G.C_ChatInfo = {
        RegisterAddonMessagePrefix = function() return 0 end,
        SendAddonMessage = function(_, msg, chatType) return deliver(chatType, nil, msg) end,
        InChatMessagingLockdown = function() return lockdown end,
    }
    _G.C_BattleNet = {
        SendGameData = function(id, _, msg) return deliver("BNET", id, msg) end,
        GetFriendAccountInfo = function(i) return friends[i] end,
        GetGameAccountInfoByID = function(id)
            for _, f in ipairs(friends) do
                if f.gameAccountInfo.gameAccountID == id then return f.gameAccountInfo end
            end
        end,
    }
    _G.BNGetNumFriends = function() return #friends end
    _G.IsInGuild = function() return opts.guild ~= false end
    _G.WOW_PROJECT_ID = 99
    _G.BNET_CLIENT_WOW = "WoW"
    ns.PlayerFullName = function() return "Me Self" end
    if opts.login ~= false then onEvent(nil, "PLAYER_LOGIN") end
end

-- Sends everything queued (ample time for the buckets) and returns what went out.
local function flush()
    for _ = 1, 50 do advance(1); ns.Transport:Pump() end
    local got = out
    out = {}
    return got
end

local function count(list, pattern, channel, target)
    local n = 0
    for _, m in ipairs(list) do
        if m.msg:find(pattern) and (not channel or m.channel == channel) and (target == nil or m.target == target) then
            n = n + 1
        end
    end
    return n
end

test("queue sends high before low", function()
    syncSetup({ login = false })
    local T = ns.Transport
    T:Send("GUILD", nil, "low", "low")
    T:Send("GUILD", nil, "high", "high")
    T:Pump()
    eq(#out, 2); eq(out[1].msg, "high"); eq(out[2].msg, "low")
end)

test("bucket allows 4 then 1 per second", function()
    syncSetup({ login = false })
    local T = ns.Transport
    for i = 1, 7 do T:Send("GUILD", nil, "g" .. i, "high") end
    T:Send("BNET", 42, "b1", "high")
    T:Pump()
    eq(count(out, "^g", "GUILD"), 4); eq(count(out, "^b", "BNET", 42), 1, "own bucket per target")
    advance(0.5); T:Pump(); eq(count(out, "^g"), 4)
    advance(0.5); T:Pump(); eq(count(out, "^g"), 5)
    advance(1); T:Pump(); eq(count(out, "^g"), 6)
    eq(out[#out].msg, "g6")
end)

test("lockdown holds the queue", function()
    syncSetup({ login = false })
    lockdown = true
    ns.Transport:Send("GUILD", nil, "x", "high")
    ns.Transport:Pump()
    eq(#out, 0)
    lockdown = false
    ns.Transport:Pump()
    eq(#out, 1)
end)

test("throttle result retries same item", function()
    syncSetup({ login = false })
    results = { 3, 8 }
    ns.Transport:Send("GUILD", nil, "first", "high")
    ns.Transport:Send("GUILD", nil, "second", "high")
    ns.Transport:Pump(); eq(#out, 0)
    ns.Transport:Pump(); eq(#out, 0)
    ns.Transport:Pump()
    eq(out[1].msg, "first"); eq(out[2].msg, "second")
end)

test("expired sighting is dropped", function()
    syncSetup({ login = false })
    lockdown = true
    ns.Transport:Send("GUILD", nil, "old", "high", clock + 180)
    ns.Transport:Send("GUILD", nil, "keep", "high", clock + 300)
    advance(181)
    lockdown = false
    ns.Transport:Pump()
    eq(#out, 1); eq(out[1].msg, "keep")
end)

test("a send error drops that item and the queue keeps going", function()
    syncSetup({ login = false })
    local send = C_ChatInfo.SendAddonMessage
    C_ChatInfo.SendAddonMessage = function(p, msg, t)
        if msg == "bad" then error("too long") end
        return send(p, msg, t)
    end
    ns.Transport:Send("GUILD", nil, "bad", "high")
    ns.Transport:Send("GUILD", nil, "good", "high")
    ns.Transport:Pump()
    eq(#out, 1); eq(out[1].msg, "good")
    ns.Transport:Pump()
    eq(#out, 1, "bad item dropped")
end)

test("own messages are ignored", function()
    syncSetup()
    flush()
    local C = ns.Codec
    onEvent(nil, "CHAT_MSG_ADDON", "KOS1", C.Hello(OWN, 5, "Me Self"), "GUILD", "Me Self")
    onEvent(nil, "CHAT_MSG_ADDON", "KOS1", C.Add(OWN, 6, { name = "Ana Smith", added = 1 }), "GUILD", "Me Self")
    onEvent(nil, "BN_CHAT_MSG_ADDON", "KOS1", C.Hello(OWN, 5, "Me Self"), "WHISPER", 42)
    eq(Store:Source(OWN), nil)
    eq(#flush(), 0)
end)

test("hello from a newer source queries it", function()
    syncSetup()
    flush()
    onEvent(nil, "BN_CHAT_MSG_ADDON", "KOS1", ns.Codec.Hello("bbbb", 3, "Bob Jones"), "WHISPER", 42)
    eq(Store:Source("bbbb").label, "Bob Jones"); eq(Store:Source("bbbb").via.bnet, true)
    ns.Transport:Pump()
    eq(count(out, "^Q|bbbb$", "BNET", 42), 1, "BNet query is immediate")
    Store:SetSource("cccc", "Cy", 4, {})
    ns.Sync:Handle(ns.Codec.Hello("cccc", 4, "Cy"), "BNET", 42)
    eq(count(flush(), "^Q|cccc"), 0, "same rev")
end)

test("Battle.net friends on the other faction are neither sent to nor heard", function()
    syncSetup({ friends = {
        { gameAccountInfo = { gameAccountID = 42, isOnline = true, clientProgram = "WoW", wowProjectID = 99, factionName = "Horde" } },
        { gameAccountInfo = { gameAccountID = 45, isOnline = true, clientProgram = "WoW", wowProjectID = 99, factionName = "Alliance" } },
        { gameAccountInfo = { gameAccountID = 46, isOnline = true, clientProgram = "WoW", wowProjectID = 99 } },
    } })
    local targets = {}
    for _, id in ipairs(ns.Transport:BNetTargets()) do targets[id] = true end
    eq(targets[42], true); eq(targets[45], nil, "other faction"); eq(targets[46], true, "unknown faction")
    onEvent(nil, "BN_CHAT_MSG_ADDON", "KOS1", ns.Codec.Hello("eeee", 3, "Eve Other"), "WHISPER", 45)
    eq(Store:Source("eeee"), nil)
    onEvent(nil, "BN_CHAT_MSG_ADDON", "KOS1", ns.Codec.Hello("ffff", 3, "Fay Same"), "WHISPER", 42)
    eq(Store:Source("ffff").label, "Fay Same")
end)

test("hello is answered once per owner", function()
    syncSetup()
    flush()
    local h = ns.Codec.Hello("bbbb", 0, "Bob")
    ns.Sync:Handle(h, "GUILD", nil)
    ns.Sync:Handle(h, "GUILD", nil)
    ns.Sync:Handle(h, "BNET", 42)
    local got = flush()
    eq(count(got, "^H|" .. OWN), 1)
    eq(count(got, "^H|" .. OWN .. "|0|Me Self$", "GUILD"), 1)
end)

test("guild reply hellos are coalesced", function()
    syncSetup()
    -- Right after our login hello: the guild heard it, no reply needed.
    ns.Sync:Handle(ns.Codec.Hello("bbbb", 0, "Bob"), "GUILD", nil)
    ns.Sync:Handle(ns.Codec.Hello("cccc", 0, "Cy"), "GUILD", nil)
    eq(count(flush(), "^H|" .. OWN, "GUILD"), 1, "only the login hello")
    -- Later: several newcomers at once get one hello between them.
    ns.Sync:Handle(ns.Codec.Hello("dddd", 0, "Di"), "GUILD", nil)
    ns.Sync:Handle(ns.Codec.Hello("eeee", 0, "Ed"), "GUILD", nil)
    advance(3)
    ns.Sync:Handle(ns.Codec.Hello("ffff", 0, "Fy"), "GUILD", nil)
    eq(count(flush(), "^H|" .. OWN, "GUILD"), 1)
end)

test("a relogged guildmate gets a fresh hello after 5 min", function()
    syncSetup()
    flush()
    local h = ns.Codec.Hello("bbbb", 0, "Bob")
    ns.Sync:Handle(h, "GUILD", nil)
    eq(count(flush(), "^H|" .. OWN), 1)
    ns.Sync:Handle(h, "GUILD", nil)
    eq(count(flush(), "^H|" .. OWN), 0, "within 5 min")
    advance(300)
    ns.Sync:Handle(h, "GUILD", nil)
    eq(count(flush(), "^H|" .. OWN, "GUILD"), 1)
end)

test("guild query is suppressed when someone else asks", function()
    syncSetup()
    flush()
    local C = ns.Codec
    ns.Sync:Handle(C.Hello("bbbb", 3, "Bob"), "GUILD", nil)
    ns.Sync:Handle(C.Query("bbbb"), "GUILD", nil)
    eq(count(flush(), "^Q|bbbb"), 0, "someone else's Q")
    ns.Sync:Handle(C.Hello("cccc", 2, "Cy"), "GUILD", nil)
    ns.Sync:Handle(C.Full("cccc", 2, {})[1], "GUILD", nil)
    eq(count(flush(), "^Q|cccc"), 0, "F at the needed rev")
    eq(Store:Source("cccc").rev, 2)
    ns.Sync:Handle(C.Hello("dddd", 2, "Di"), "GUILD", nil)
    ns.Transport:Pump()
    eq(count(out, "^Q|dddd"), 0, "delayed")
    eq(count(flush(), "^Q|dddd", "GUILD"), 1)
end)

test("full list resend limited per rev", function()
    syncSetup()
    Store:Tag("Ana Smith", "x")
    flush()
    local q = ns.Codec.Query(OWN)
    ns.Sync:Handle(q, "GUILD", nil)
    ns.Sync:Handle(q, "GUILD", nil)
    ns.Sync:Handle(q, "BNET", 42)
    local got = flush()
    eq(count(got, "^F|" .. OWN .. "|1|1|1|Ana Smith", "GUILD"), 1)
    eq(count(got, "^F|", "BNET", 42), 1, "another channel")
    ns.Sync:Handle(q, "GUILD", nil)
    eq(count(flush(), "^F|"), 0, "within 60 s")
    Store:Tag("Bo Lee")
    flush()
    ns.Sync:Handle(q, "GUILD", nil)
    eq(count(flush(), "^F|" .. OWN .. "|2|"), 1, "new rev")
    advance(60)
    ns.Sync:Handle(q, "GUILD", nil)
    eq(count(flush(), "^F|"), 1, "after 60 s")
end)

test("a hello below the stored rev refetches the list", function()
    syncSetup()
    flush()
    Store:SetSource("bbbb", "Bob", 10, { { name = "Ana Smith", added = 1 } })
    ns.Sync:Handle(ns.Codec.Hello("bbbb", 3, "Bob"), "BNET", 42)
    eq(count(flush(), "^Q|bbbb$", "BNET", 42), 1)
    ns.Sync:Handle(ns.Codec.Full("bbbb", 3, { { name = "Cy Jones", added = 1 } })[1], "BNET", 42)
    eq(Store:Source("bbbb").rev, 3)
    eq(Store:OnList("Ana Smith"), false); eq(Store:OnList("Cy Jones"), true)
    ns.Sync:Handle(ns.Codec.Add("bbbb", 4, { name = "Di Fox", added = 1 }), "BNET", 42)
    eq(Store:OnList("Di Fox"), true, "deltas follow again")
end)

test("a huge list arrives whole and isn't resent while it's still sending", function()
    syncSetup()
    flush()
    for i = 1, 200 do now = 1000 + i; Store:Tag("Name" .. i .. " Smith", ("r"):rep(100)) end
    while #flush() > 0 do end
    ns.Sync:Handle(ns.Codec.Query(OWN), "BNET", 42)
    local got = flush()
    local fs = {}
    for _, m in ipairs(got) do
        if m.msg:find("^F|") then fs[#fs + 1] = (m.msg:gsub("^F|" .. OWN, "F|bbbb")) end
    end
    assert(#fs > 0)
    eq(#fs, ns.Codec.Decode(fs[1]).n, "every chunk went out")
    for _, f in ipairs(fs) do ns.Sync:Handle(f, "BNET", 43) end
    eq(Store:Source("bbbb").rev, Store:Rev(), "receiver accepted it")
    assert(Store:OnList("Name200 Smith"), "newest entries kept")
    advance(15) -- 65 s after the query, within (send time + 60 s)
    ns.Sync:Handle(ns.Codec.Query(OWN), "BNET", 42)
    eq(count(flush(), "^F|"), 0)
end)

test("guild hello waits for a guild and for our name", function()
    syncSetup({ guild = false, login = false })
    local name
    ns.PlayerFullName = function() return name end
    onEvent(nil, "PLAYER_LOGIN")
    eq(#flush(), 0, "no name yet")
    name = "Me Self"
    local got = flush()
    eq(count(got, "^H|" .. OWN .. "|0|Me Self$", "BNET", 42), 1)
    eq(count(got, "^H|", "GUILD"), 0)
    IsInGuild = function() return true end
    onEvent(nil, "PLAYER_GUILD_UPDATE", "player")
    onEvent(nil, "PLAYER_GUILD_UPDATE", "player")
    eq(count(flush(), "^H|" .. OWN .. "|0|Me Self$", "GUILD"), 1)
end)

local function bigList()
    local list = {}
    for i = 1, 30 do
        list[i] = { name = "Name" .. i .. " Smith", added = i, reason = ("r"):rep(40) }
    end
    return list
end

test("chunks reassemble out of order", function()
    syncSetup()
    flush()
    local chunks = ns.Codec.Full("bbbb", 5, bigList())
    assert(#chunks >= 3, #chunks)
    for i = #chunks, 2, -1 do ns.Sync:Handle(chunks[i], "BNET", 42) end
    ns.Sync:Handle(chunks[3], "BNET", 42)
    eq(Store:Source("bbbb").rev, 0, "incomplete")
    ns.Sync:Handle((chunks[1]:gsub("^(F|bbbb|5|1|)%d+", "%1" .. (#chunks + 1))), "BNET", 42)
    ns.Sync:Handle((chunks[1]:gsub("^(F|bbbb|5|)1", "%1" .. "0")), "BNET", 42)
    eq(Store:Source("bbbb").rev, 0, "bad chunks dropped")
    ns.Sync:Handle(chunks[1], "BNET", 42)
    eq(Store:Source("bbbb").rev, 5)
    eq(Store:OnList("Name30 Smith"), true); eq(Store:OnList("Name1 Smith"), true)
end)

test("incomplete chunk set expires", function()
    syncSetup()
    flush()
    local chunks = ns.Codec.Full("bbbb", 5, bigList())
    ns.Sync:Handle(chunks[1], "BNET", 42)
    advance(20)
    ns.Sync:Handle(chunks[2], "BNET", 42)
    advance(20)
    for i = 3, #chunks - 1 do ns.Sync:Handle(chunks[i], "BNET", 42) end
    advance(31)
    ns.Sync:Handle(chunks[#chunks], "BNET", 42)
    eq(Store:Source("bbbb").rev, 0)
    for i = 1, #chunks do ns.Sync:Handle(chunks[i], "BNET", 42) end
    eq(Store:Source("bbbb").rev, 5)
end)

test("delta gap requests full list", function()
    syncSetup()
    flush()
    local C = ns.Codec
    ns.Sync:Handle(C.Add("bbbb", 1, { name = "Ana Smith", added = 1 }), "BNET", 42)
    eq(Store:Source("bbbb").rev, 1, "new source starts at rev 0")
    eq(Store:OnList("Ana Smith"), true)
    ns.Sync:Handle(C.Del("bbbb", 3, "Ana Smith"), "BNET", 42)
    eq(count(flush(), "^Q|bbbb$", "BNET", 42), 1)
    ns.Sync:Handle(C.Del("bbbb", 1, "Ana Smith"), "BNET", 42)
    eq(count(flush(), "^Q|"), 0, "stale delta")
    ns.Sync:Handle(C.Del("bbbb", 2, "Ana Smith"), "BNET", 42)
    eq(Store:OnList("Ana Smith"), false)
    ns.Sync:Handle(C.Add("bbbb", 9, { name = "Ana Smith", added = 1 }), "GUILD", nil)
    eq(count(flush(), "^Q|bbbb$", "GUILD"), 1, "guild gap")
end)

test("local tag broadcasts an add to guild and bnet", function()
    syncSetup()
    local got = flush()
    eq(count(got, "^H|" .. OWN .. "|0|Me Self$", "GUILD"), 1, "login hello")
    eq(count(got, "^H|", "BNET", 42), 1); eq(count(got, "^H|", "BNET", 43), 0); eq(count(got, "^H|", "BNET", 44), 0)
    Store:Tag("Ana Smith", "rude")
    got = flush()
    eq(count(got, "^A|" .. OWN .. "|1|Ana Smith|", "GUILD"), 1)
    eq(count(got, "^A|" .. OWN .. "|1|Ana Smith|", "BNET", 42), 1)
    eq(#got, 2)
    Store:Untag("Ana Smith")
    got = flush()
    eq(count(got, "^D|" .. OWN .. "|2|Ana Smith$", "GUILD"), 1); eq(count(got, "^D|", "BNET", 42), 1)
    friends[3].gameAccountInfo.isOnline = true
    onEvent(nil, "BN_FRIEND_INFO_CHANGED", 3)
    onEvent(nil, "BN_FRIEND_INFO_CHANGED", 3)
    got = flush()
    eq(#got, 1); eq(count(got, "^H|" .. OWN .. "|2|", "BNET", 44), 1, "friend came online")
end)

test("sighting shared at most every 180 s per target", function()
    syncSetup()
    flush()
    local s = { time = 500, zone = "Duskwood", level = 30 }
    ns.Sync:ShareSighting("Ana Smith", s)
    ns.Sync:ShareSighting("ana smith", s)
    ns.Sync:ShareSighting("Bo Lee", s)
    local got = flush()
    eq(count(got, "^S|" .. OWN .. "|Ana Smith|500|Duskwood|30", "GUILD"), 1)
    eq(count(got, "^S|.*Ana Smith", "BNET", 42), 1)
    eq(count(got, "^S|.*Bo Lee"), 2)
    advance(130)
    ns.Sync:ShareSighting("Ana Smith", s)
    eq(count(flush(), "^S|"), 2, "180 s after the first")
    -- Received: kept with the source's label.
    Store:Tag("Cy Jones")
    Store:Touch("bbbb", "Bob Jones")
    ns.Sync:Handle(ns.Codec.Sight("bbbb", "Cy Jones", { time = 900, zone = "Westfall" }), "GUILD", nil)
    eq(Store:Sighting("Cy Jones").by, "Bob Jones"); eq(Store:Sighting("Cy Jones").zone, "Westfall")
end)

-- Detect ------------------------------------------------------------------------

local sounds, shared, clock
local function detectSetup(units)
    units.player = units.player or { first = "Me", last = "Myself" }
    setup(nil, { "Plates", "Detect" })
    clock = 0
    sounds, shared = 0, 0
    _G.GetTime = function() return clock end
    _G.GetZoneText = function() return "Elwynn Forest" end
    _G.SOUNDKIT = { RAID_WARNING = 8959 }
    _G.PlaySound = function() sounds = sounds + 1 end
    _G.C_NamePlate = { GetNamePlateForUnit = function() return nil end, GetNamePlates = function() return {} end }
    _G.UnitIsPlayer = function(u) return units[u].player ~= false end
    _G.UnitNameUnmodified = function(u) return units[u].first, units[u].last end
    _G.UnitLevel = function(u) return units[u].level end
    _G.UnitClass = function(u) return "Warrior", units[u].class end
    _G.UnitRace = function(u) return "Human", units[u].race end
    ns.Sync = { ShareSighting = function() shared = shared + 1 end }
end

test("secret unit fields are skipped", function()
    detectSetup({ target = { first = "Ana", last = "Smith", level = 60, class = "SECRET", race = "Human" } })
    _G.issecretvalue = function(v) return v == "SECRET" end
    local name, info = ns.Detect.UnitInfo("target")
    eq(name, "Ana Smith"); eq(info.class, nil); eq(info.level, 60); eq(info.race, "Human")
    _G.issecretvalue = function(v) return v == "Ana" end
    eq(ns.Detect.UnitInfo("target"), nil, "secret name")
    _G.issecretvalue = nil
end)

test("non-players are ignored", function()
    detectSetup({ target = { player = false, first = "Boar", last = "Wild" } })
    Store:Tag("Boar Wild")
    ns.Detect:Check("target")
    eq(ns.Detect.UnitInfo("target"), nil)
    eq(sounds, 0); eq(shared, 0)
end)

test("sound respects cooldown per player", function()
    detectSetup({ target = { first = "Ana", last = "Smith", level = 60, class = "MAGE", race = "Human" },
        mouseover = { first = "Bob", last = "Jones", level = 60, class = "ROGUE", race = "Orc" } })
    Store:Tag("Ana Smith"); Store:Tag("Bob Jones")
    ns.Detect:Check("target"); clock = 30; ns.Detect:Check("target")
    eq(sounds, 1, "same player within cooldown")
    ns.Detect:Check("mouseover")
    eq(sounds, 2, "different player")
    clock = 61; ns.Detect:Check("target")
    eq(sounds, 3, "after cooldown")
    eq(shared, 4)
end)

test("warning text names who tagged them and why", function()
    detectSetup({ target = { first = "Ana", last = "Smith" } })
    local alerts = {}
    _G.RaidWarningUtil = { AddMessage = function(t) alerts[#alerts + 1] = t end }
    eq(ns.Detect.AlertText("Ana Smith", {
        { entry = { reason = "ganked me" } },
        { owner = "bbbb", label = "Bob Jones", entry = { reason = "" } },
        { owner = "cccc", entry = { reason = "camps FP" } },
    }), "KoS: Ana Smith\nby you: ganked me\nby Bob Jones\nby ?: camps FP")
    ns.settings.popup = true
    Store:Tag("Ana Smith", "ganked me")
    ns.Detect:Check("target")
    eq(alerts[1], "KoS: Ana Smith\nby you: ganked me")
    _G.RaidWarningUtil = nil
end)

test("restyling a frame reuses its border and glow", function()
    detectSetup({})
    local made = 0
    local function widget()
        local w = {}
        setmetatable(w, { __index = function(_, k)
            if k == "CreateTexture" then return function() return widget() end end
            if k == "CreateAnimationGroup" then return function() return widget() end end
            if k == "CreateAnimation" then return function() return widget() end end
            if k == "IsPlaying" then return function() return false end end
            if k == "GetFrameLevel" then return function() return 1 end end
            return function() end
        end })
        return w
    end
    _G.CreateFrame = function() made = made + 1; return widget() end
    local base = widget()
    base.GetSize = function() return 100, 10 end
    base.GetFrameStrata = function() return "LOW" end
    local frame = widget()
    frame.GetParent = function() return base end
    frame.healthBar = widget()
    ns.settings.glow = true
    ns.KosPlates.Style(frame); ns.KosPlates.Unstyle(frame); ns.KosPlates.Style(frame)
    ns.KosPlates.Unstyle(frame); ns.KosPlates.Style(frame)
    eq(made, 2, "border + glow created once")
end)

test("long words are broken where they reach the width", function()
    local t = ""
    local meter = { SetText = function(_, x) t = x end, GetUnboundedStringWidth = function() return #t * 6 end }
    eq(ns.BreakLongWords(("a"):rep(25) .. " ok", 60, meter), ("a"):rep(10) .. "\n" .. ("a"):rep(10) .. "\n" .. ("a"):rep(5) .. " ok")
    eq(ns.BreakLongWords("short words stay", 60, meter), "short words stay")
end)

test("tooltip shows a received entry without a reason", function()
    local addLines
    _G.Enum = { TooltipDataType = { Unit = 2 } }
    _G.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) addLines = fn end }
    _G.date = os.date
    detectSetup({ target = { first = "Ana", last = "Smith", level = 60, class = "MAGE", race = "Human" } })
    assert(loadfile("KillOnSight/Tooltip.lua"))("KillOnSight", ns)
    Store:SetSource("bbbb", "Bob", 1, { ns.Codec.Decode(ns.Codec.Full("bbbb", 1, { { name = "Ana Smith", added = 1 } })[1]).entries[1] })
    local lines = {}
    addLines({ GetUnit = function() return "Ana Smith", "target" end, AddLine = function(_, t) lines[#lines + 1] = t end })
    eq(lines[1], "KoS (Bob) |cff999999" .. "(added " .. ns.Ago(GetServerTime() - 1) .. ")" .. "|r")
    eq(#lines, 1)
    _G.TooltipDataProcessor, _G.Enum = nil, nil
end)

test("nameplate update ignores a frame still showing another unit", function()
    detectSetup({ nameplate1 = { first = "Ana", last = "Smith" }, nameplate2 = { first = "Bo", last = "Lee" } })
    local frame = { unit = "nameplate2" }
    _G.C_NamePlate.GetNamePlateForUnit = function() return { UnitFrame = frame } end
    local updated, retried = 0, 0
    ns.KosPlates.Update = function() updated = updated + 1 end
    _G.C_Timer.After = function() retried = retried + 1 end
    ns.KosPlates.UpdateUnit("nameplate1")
    eq(updated, 0); eq(retried, 1)
    frame.unit = "nameplate1"
    ns.KosPlates.UpdateUnit("nameplate1")
    eq(updated, 1)
    ns.KosPlates.UpdateUnit("target")
    eq(updated, 2, "target's plate")
end)

test("a pooled plate is re-checked even when its new unit has a secret name", function()
    detectSetup({ nameplate1 = { first = "SECRET", last = "Smith" } })
    _G.issecretvalue = function(v) return v == "SECRET" end
    local checked = 0
    ns.KosPlates.UpdateUnit = function() checked = checked + 1 end
    ns.Detect:Check("nameplate1")
    _G.issecretvalue = nil
    eq(checked, 1)
end)

test("ago formats minutes, hours, days", function()
    setup()
    eq(ns.Ago(30), "just now")
    eq(ns.Ago(300), "5 minutes ago")
    eq(ns.Ago(60), "a minute ago")
    eq(ns.Ago(3600), "an hour ago")
    eq(ns.Ago(7200), "2 hours ago")
    eq(ns.Ago(86400 + 5), "yesterday")
    eq(ns.Ago(259200), "3 days ago")
    eq(ns.Ago(15 * 86400), "2 weeks ago")
    eq(ns.Ago(65 * 86400), "2 months ago")
    eq(ns.Ago(400 * 86400), "a year ago")
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
