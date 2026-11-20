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

local ns, Store, now

local function setup(saved)
    _G.print = function() end
    _G.KillOnSightSettings = nil
    _G.KillOnSightDB = saved
    now = 1000
    _G.GetServerTime = function() return now end
    _G.C_Timer = { After = function() end }
    local onEvent
    _G.CreateFrame = function()
        return { RegisterEvent = function() end, Hide = function() end, SetShown = function() end,
            SetScript = function(_, name, fn) if name == "OnEvent" then onEvent = fn end end }
    end
    ns = {}
    for _, file in ipairs({ "Common", "Core", "Store", "Codec" }) do
        assert(loadfile("KillOnSight/" .. file .. ".lua"))("KillOnSight", ns)
    end
    Store = ns.Store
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
    eq(KillOnSightDB.overlay.bbbb, nil)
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
    local name = ("N"):rep(12) .. " " .. ("S"):rep(12)
    local e = { name = name, added = 1700000000, level = 60, class = "DEATHKNIGHT", race = "Scourge", reason = ("\195\169"):rep(150) }
    assert(#C.Add("abcd", 123456, e) <= 255)
    assert(#C.Sight("abcd", name, { time = 1700000000, zone = ("\195\169"):rep(100), level = 60, class = "DEATHKNIGHT", race = "Scourge" }) <= 255)
    local list = {}
    for i = 1, 200 do list[i] = e end
    local chunks = C.Full("abcd", 123456, list)
    local total = 0
    for _, c in ipairs(chunks) do
        assert(#c <= 255, #c)
        total = total + #C.Decode(c).entries
    end
    eq(total, 200)
    eq(C.Decode(chunks[#chunks]).i, #chunks); eq(C.Decode(chunks[1]).n, #chunks)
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

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
