-- luajit tests/run.lua (from pvp-log/): the log, summary and saved data.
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

local ns, now, onEvent

local function setup(saved)
    _G.print = function() end
    _G.PvPLogSettings = nil
    _G.PvPLogDB = saved
    now = 1000
    _G.GetTime = function() return now end
    _G.GetServerTime = function() return now end
    _G.C_Timer = { After = function() end, NewTicker = function() end }
    _G.issecretvalue = nil
    local errors = {}
    _G.geterrorhandler = function() return function(err) errors[#errors + 1] = err end end
    _G.CreateFrame = function()
        return { RegisterEvent = function() end, Hide = function() end, SetShown = function() end,
            SetScript = function(_, name, fn) if name == "OnEvent" then onEvent = fn end end }
    end
    ns = {}
    for _, file in ipairs({ "Common", "Core", "Summary", "Log", "Record", "Tooltip" }) do
        assert(loadfile("PvPLog/" .. file .. ".lua"))("PvPLog", ns)
    end
    -- The settings UI is the game's; the options window is covered by shared/tests.
    for _, m in ipairs({ "Begin", "Button", "End" }) do ns.Options[m] = function() end end
    ns.MinimapButton.Checkbox = function() end
    local raw = onEvent
    onEvent = function(...)
        raw(...)
        if #errors > 0 then error(errors[1], 0) end
    end
    onEvent(nil, "ADDON_LOADED", "PvPLog")
end

test("a fresh load creates an empty PvPLogDB", function()
    setup()
    eq(PvPLogDB, ns.db)
    eq(PvPLogDB.version, 1)
    eq(next(PvPLogDB.encounters), nil)
    eq(next(PvPLogDB.tallies), nil)
end)

local function stubSummary(q)
    local calls = { closed = 0 }
    ns.Summary = ns.Summary or {}
    ns.Summary.Qualifies = function() return q end
    ns.Summary.Close = function() calls.closed = calls.closed + 1 end
    return calls
end
local function start(t, info) return ns.Log:CombatStarted(t, t, info or { zone = "Z", recorder = "A B", self = "P-1", seen = {} }) end

test("combat opens, end after grace closes", function()
    setup(); stubSummary(true)
    local enc = start(100)
    ns.Log:CombatEnded(110)
    ns.Log:Tick(124, 124)
    eq(enc.open, true)
    ns.Log:Tick(125.1, 125)
    eq(enc.open, nil)
    eq(enc.ended, 125)
    eq(#ns.db.encounters, 1)
end)

test("re-entering combat inside grace continues", function()
    setup(); stubSummary(true)
    start(100); ns.Log:CombatEnded(110); ns.Log:Tick(126, 126)
    start(136)
    eq(#ns.db.encounters, 1)
    eq(ns.Log:Open(), ns.db.encounters[1])
end)

test("combat resumed during grace, before Tick, keeps one open encounter", function()
    setup(); stubSummary(true)
    local enc = start(100); ns.Log:CombatEnded(110)
    start(115)
    eq(#ns.db.encounters, 1)
    eq(ns.Log:Open(), enc)
    ns.Log:Tick(200, 200)
    eq(enc.open, true)
end)

test("after grace a new encounter gets carry", function()
    setup(); stubSummary(true)
    start(100)
    ns.Log:Add(105, { e = "SENT", name = "X Y" })
    ns.Log:CombatEnded(110); ns.Log:Tick(126, 126)
    local b = start(186)
    eq(#b.carry, 1)
    eq(b.carry[1].e, "SENT")
    eq(b.carry[1].t < 0, true)
    ns.Log:CombatEnded(190); ns.Log:Tick(206, 206)
    local c = start(406)
    eq(#c.carry, 0)
end)

test("non-PvP is discarded", function()
    setup(); stubSummary(false)
    start(100); ns.Log:CombatEnded(110); ns.Log:Tick(126, 126)
    eq(#ns.db.encounters, 0)
end)

test("reload keeps it; login closes it once", function()
    setup(); stubSummary(true)
    start(100)
    ns.Log:Add(107, { e = "SENT" })
    local saved = PvPLogDB
    setup(saved)
    local calls = stubSummary(true)
    local enc = ns.db.encounters[1]
    eq(enc.open, true)
    ns.Log:Resume(5000, 5000, true, "A B")
    eq(enc.open, nil)
    eq(enc.ended, enc.start + 7)
    ns.Log:Resume(5001, 5001, true, "A B")
    eq(enc.ended, enc.start + 7)
    eq(calls.closed, 1)
end)

test("a new client session writes nothing into last session's encounter", function()
    setup(); stubSummary(true)
    start(100)
    ns.Log:Add(107, { e = "SENT" })
    setup(PvPLogDB) -- a fresh client session: GetTime() restarted
    local calls = stubSummary(true)
    local enc = ns.db.encounters[1]
    ns.Log:Add(3, { e = "AURA" })
    ns.Log:Tick(4, 5000)
    eq(ns.Log:Late(5000, { e = "UNIT_DIED", guid = "G1" }, "A B"), false)
    eq(#enc.events, 1, "events")
    eq(enc.open, true)
    ns.Log:Resume(5, 5000, true, "A B")
    eq(enc.open, nil)
    eq(enc.ended, 107)
    eq(#enc.events, 1)
    eq(calls.closed, 1)
end)

test("reload mid-fight keeps the encounter, stamps rebased from its start", function()
    setup(); stubSummary(true)
    start(100)
    ns.Log:Add(107, { e = "SENT" })
    setup(PvPLogDB)
    stubSummary(true)
    local enc = ns.db.encounters[1]
    ns.Log:Resume(50, 112, false, "A B") -- GetTime() is anything; server time moved 12 s
    eq(ns.Log:Open(), enc)
    ns.Log:Add(53, { e = "SENT" })
    eq(enc.events[2].t, 15)
    eq(enc.last, 15)
end)

test("a stale encounter is closed at its last entry without isInitialLogin", function()
    setup(); stubSummary(true)
    start(100)
    ns.Log:Add(107, { e = "SENT" })
    setup(PvPLogDB)
    stubSummary(true)
    local enc = ns.db.encounters[1]
    ns.Log:Resume(50, 9000, false, "A B")
    eq(enc.open, nil)
    eq(enc.ended, 107)
    eq(ns.Log:Open(), nil)
end)

test("a reload onto another character closes the encounter", function()
    setup(); stubSummary(true)
    start(100)
    setup(PvPLogDB)
    stubSummary(true)
    ns.Log:Resume(50, 105, false, "C D")
    eq(ns.db.encounters[1].open, nil)
end)

test("carry and late kills stay with the character that recorded them", function()
    setup(); stubSummary(true)
    start(100, { zone = "Z", recorder = "A B", self = "P-1", seen = { G1 = { name = "En Emy", side = "enemy" } } })
    ns.Log:Add(105, { e = "SENT", name = "En Emy" })
    ns.Log:CombatEnded(110); ns.Log:Tick(126, 126)
    eq(ns.Log:Late(130, { e = "UNIT_DIED", guid = "G1" }, "C D"), false)
    local b = start(186, { zone = "Z", recorder = "C D", self = "P-2", seen = {} })
    eq(#b.carry, 0)
    eq(b.participants.G1, nil)
end)

test("late kill appends inside the window only", function()
    setup(); stubSummary(true)
    start(100, { zone = "Z", recorder = "A B", self = "P-1", seen = { G1 = { name = "En Emy", side = "enemy" } } })
    ns.Log:CombatEnded(110); ns.Log:Tick(126, 126)
    eq(ns.Log:Late(186, { e = "UNIT_DIED", guid = "G1" }, "A B"), true)
    eq(#ns.db.encounters[1].events, 1)
    eq(ns.Log:Late(326, { e = "UNIT_DIED", guid = "G1" }, "A B"), false)
end)

-- Summary ------------------------------------------------------------------------

local A, B, C, ME = "Player-1-A", "Player-1-B", "Player-1-C", "P-me"
local function enc(events, participants, carry)
    return {
        start = 5000, ended = 5200, zone = "Feralas", self = ME,
        participants = participants or {
            [ME] = { name = "Me Self", side = "self" },
            [A] = { name = "Ana Smith", class = "MAGE", race = "Orc", side = "enemy" },
            [B] = { name = "Bo Brown", side = "enemy" },
            [C] = { name = "Cy Clark", side = "ally", inCombat = true },
        },
        carry = carry or {}, events = events,
    }
end
local function sum(e) return ns.Summary.Summarize(e) end
local function count(r, guid, field) return r[guid] and r[guid][field] or 0 end

test("cast then death is a kill", function()
    setup()
    local r = sum(enc({ { t = 10, e = "SENT", name = "Ana Smith" }, { t = 30, e = "UNIT_DIED", guid = A } }))
    eq(count(r, A, "kills"), 1); eq(count(r, A, "killingBlows"), 0)
end)

test("a <secret> SENT target never matches a participant by name", function()
    setup()
    local ps = { [ME] = { name = "Me Self", side = "self" }, [A] = { name = "<secret>", side = "enemy" } }
    local e = enc({ { t = 10, e = "SENT", name = "<secret>" }, { t = 30, e = "UNIT_DIED", guid = A } }, ps)
    eq(count(sum(e), A, "kills"), 0)
    eq(ns.Summary.Qualifies({ participants = ps, events = { { t = 10, e = "SENT", name = "<secret>" } } }), false)
end)

test("UNIT_DIED plus PARTY_KILL is one kill, with killing blow", function()
    setup()
    local r = sum(enc({ { t = 10, e = "SENT", name = "ana smith" }, { t = 30.0, e = "UNIT_DIED", guid = A },
        { t = 30.4, e = "PARTY_KILL", attacker = ME, target = A } }))
    eq(count(r, A, "kills"), 1); eq(count(r, A, "killingBlows"), 1)
end)

test("killed twice after a res", function()
    setup()
    local r = sum(enc({ { t = 10, e = "SENT", name = "Ana Smith" }, { t = 30, e = "UNIT_DIED", guid = A },
        { t = 100, e = "SENT", name = "Ana Smith" }, { t = 110, e = "UNIT_DIED", guid = A } }))
    eq(count(r, A, "kills"), 2)
end)

test("engagement older than 120 s doesn't count", function()
    setup()
    local r = sum(enc({ { t = 0, e = "SENT", name = "Ana Smith" }, { t = 121, e = "UNIT_DIED", guid = A } }))
    eq(count(r, A, "kills"), 0)
end)

test("carry engagement counts", function()
    setup()
    local r = sum(enc({ { t = 20, e = "UNIT_DIED", guid = A } }, nil, { { t = -50, e = "SENT", name = "Ana Smith" } }))
    eq(count(r, A, "kills"), 1)
end)

test("help to the known killer is an assist; help to someone else isn't", function()
    setup()
    local r = sum(enc({ { t = 5, e = "SENT", name = "Cy Clark" }, { t = 20, e = "PARTY_KILL", attacker = C, target = A } }))
    eq(count(r, A, "assists"), 1); eq(count(r, A, "kills"), 0)
    r = sum(enc({ { t = 5, e = "SENT", name = "Cy Clark" }, { t = 20, e = "PARTY_KILL", attacker = "Player-1-D", target = A } }))
    eq(count(r, A, "assists"), 0)
end)

test("unknown killer: help to an ally in combat is an assist", function()
    setup()
    local r = sum(enc({ { t = 5, e = "SENT", name = "Cy Clark" }, { t = 20, e = "UNIT_DIED", guid = A } }))
    eq(count(r, A, "assists"), 1)
    local e = enc({ { t = 5, e = "SENT", name = "Cy Clark" }, { t = 20, e = "UNIT_DIED", guid = A } })
    e.participants[C].inCombat = false
    eq(count(sum(e), A, "assists"), 0)
    e = enc({ { t = 5, e = "SENT", name = "Cy Clark" }, { t = 20, e = "UNIT_DIED", guid = A } })
    e.participants[C].side = "bystander"
    eq(count(sum(e), A, "assists"), 1, "bystander in combat")
    e.participants[C].inCombat = false
    eq(count(sum(e), A, "assists"), 0, "bystander out of combat")
end)

test("self-casts and enemy-named help give no assist", function()
    setup()
    local r = sum(enc({ { t = 5, e = "SENT", name = "Me Self" }, { t = 6, e = "SENT", name = "Bo Brown" },
        { t = 20, e = "UNIT_DIED", guid = A } }))
    eq(count(r, A, "assists"), 0); eq(count(r, A, "kills"), 0)
end)

test("death credits recap players and recent targeters once each", function()
    setup()
    local r = sum(enc({ { t = 10, e = "TARGETING_YOU", guid = B }, { t = 50, e = "PLAYER_DEAD", recap = {
        { sourceGUID = A }, { sourceGUID = A }, { sourceGUID = "Pet-0-1" } } } }))
    eq(count(r, A, "deaths"), 1); eq(count(r, B, "deaths"), 1)
    eq(r["Pet-0-1"], nil)
    eq(r[A].engaged, true)
end)

test("secret targeting credits nobody", function()
    setup()
    local e = enc({ { t = 10, e = "TARGETING_YOU", guid = "<secret>" }, { t = 50, e = "PLAYER_DEAD", recap = {} } })
    eq(next(sum(e)), nil)
    eq(ns.Summary.Qualifies(enc({ { t = 10, e = "TARGETING_YOU", guid = "<secret>" } })), false)
    eq(ns.Summary.Qualifies(enc({ { t = 10, e = "TARGETING_YOU", guid = B } })), true)
end)

test("Close twice replaces, not adds", function()
    setup()
    local e = enc({ { t = 10, e = "SENT", name = "Ana Smith" }, { t = 30, e = "UNIT_DIED", guid = A } })
    ns.Summary.Close(e)
    e.events[#e.events + 1] = { t = 60, e = "PLAYER_DEAD", recap = { { sourceGUID = A } } }
    ns.Summary.Close(e)
    local tA = ns.db.tallies["?"][A]
    eq(tA.kills, 1); eq(tA.deaths, 1); eq(tA.assists, 0)
    eq(tA.name, "Ana Smith"); eq(tA.class, "MAGE"); eq(tA.lastFought, 5200); eq(tA.lastZone, "Feralas")
end)

test("tallies are kept per realm and faction; old encounters get theirs worked out", function()
    setup()
    local e = enc({})
    e.group = "6951-Horde"
    eq(ns.Summary.GroupOf(e), "6951-Horde", "stored")
    e = enc({})
    e.self = "Player-6951-00AA"
    e.participants[e.self] = { name = "Me Self", side = "self", faction = "Alliance" }
    eq(ns.Summary.GroupOf(e), "6951-Alliance", "own faction")
    e.participants[e.self].faction = nil
    e.participants[A].faction = "Alliance"
    eq(ns.Summary.GroupOf(e), "6951-Horde", "opposite of the enemies")
    e.participants[A].faction = nil
    eq(ns.Summary.GroupOf(e), "?", "can't tell")

    local h = enc({ { t = 10, e = "SENT", name = "Ana Smith" }, { t = 30, e = "UNIT_DIED", guid = A } })
    h.group = "6951-Horde"
    ns.Summary.Close(h)
    local a = enc({ { t = 10, e = "SENT", name = "Ana Smith" }, { t = 30, e = "UNIT_DIED", guid = A } })
    a.group = "6842-Horde"
    ns.Summary.Close(a)
    eq(ns.db.tallies["6951-Horde"][A].kills, 1)
    eq(ns.db.tallies["6842-Horde"][A].kills, 1, "not added together")
end)

test("rules version change rebuilds", function()
    setup()
    local e = enc({ { t = 10, e = "SENT", name = "Ana Smith" }, { t = 30, e = "UNIT_DIED", guid = A } })
    e.pvp = true
    ns.db.encounters[1] = e
    ns.Summary.Close(e)
    -- Version 1 kept one flat set keyed by GUID.
    ns.db.tallies = { [A] = { kills = 99 }, ["Player-1-Z"] = { kills = 5 } }
    ns.db.rulesVersion = 1
    setup(PvPLogDB)
    eq(ns.db.tallies["?"][A].kills, 1)
    eq(ns.db.tallies[A], nil)
    eq(ns.db.tallies["Player-1-Z"], nil)
    eq(ns.db.rulesVersion, ns.Summary.RULES_VERSION)
end)

-- Record ------------------------------------------------------------------------

local SECRET = setmetatable({}, { __tostring = function() return "SECRET" end })
local function client(units)
    _G.issecretvalue = function(v) return v == SECRET end
    local function u(unit) return units[unit] or {} end
    _G.UnitIsPlayer = function(unit) return u(unit).guid ~= nil end
    _G.UnitGUID = function(unit) return u(unit).guid end
    _G.UnitNameUnmodified = function(unit) return u(unit).first, u(unit).last end
    _G.UnitLevel = function() return 10 end
    _G.UnitClass = function() return "Mage", "MAGE" end
    _G.UnitRace = function() return "Orc", "Orc" end
    _G.UnitSex = function() return 2 end
    _G.GetGuildInfo = function() return nil end
    _G.UnitFactionGroup = function(unit) return u(unit).faction end
    _G.UnitCanAttack = function(_, unit) return u(unit).faction ~= u("player").faction end
    _G.UnitAffectingCombat = function(unit) return u(unit).combat or false end
    _G.UnitInParty = function(unit) return u(unit).party or false end
    _G.UnitInRaid = function() return nil end
    _G.UnitIsUnit = function(a, b) return a == b end
    _G.UnitExists = function(unit) return units[unit] ~= nil end
    _G.IsInInstance = function() return false end
    _G.UnitIsPVP = function() return false end
    _G.GetZoneText = function() return "Feralas" end
    _G.C_Map = { GetBestMapForUnit = function() return 1 end,
        GetPlayerMapPosition = function() return { GetXY = function() return 0.5, 0.5 end } end }
    _G.GetPlayerInfoByGUID = function() return "Mage", "MAGE", "Orc", "Orc", 2, "Ana Smith", "", 10 end
end
local PLAYER = { guid = "Player-1-ME", first = "Me", last = "Self", faction = "Horde" }
local function enterWorld(initial) onEvent(nil, "PLAYER_ENTERING_WORLD", initial or false) end

test("nothing is recorded before the first PLAYER_ENTERING_WORLD", function()
    setup(); stubSummary(true)
    start(100)
    ns.Log:Add(107, { e = "SENT" })
    now = 3
    setup(PvPLogDB)
    now = 3
    client({ player = PLAYER })
    local enc = ns.db.encounters[1]
    onEvent(nil, "UNIT_FLAGS", "player")
    onEvent(nil, "UNIT_AURA", "player", { isFullUpdate = true })
    ns.Record.Tick()
    eq(#enc.events, 1, "events")
    enterWorld(true)
    eq(enc.open, nil)
    eq(enc.ended, 107)
    eq(#enc.events, 1)
end)

test("a secret recap name doesn't become a participant name", function()
    setup()
    client({ player = PLAYER })
    _G.GetPlayerInfoByGUID = function() return nil end
    _G.C_DeathRecap = { GetRecapEvents = function() return { { sourceGUID = "Player-1-A", sourceName = SECRET } } end }
    enterWorld(true)
    onEvent(nil, "PLAYER_REGEN_DISABLED")
    local enc = ns.Log:Open()
    onEvent(nil, "PLAYER_DEAD")
    eq(enc.participants["Player-1-A"].name, nil)
end)

test("a secret GUID never becomes a participant", function()
    setup()
    client({ player = PLAYER, target = { guid = SECRET, first = "Ana", last = "Smith", faction = "Alliance" } })
    eq(ns.Record.Participant("target"), nil)
    client({ player = PLAYER, target = { guid = "Player-1-A", first = "Ana", last = "Smith", faction = "Alliance" } })
    local guid, p = ns.Record.Participant("target")
    eq(guid, "Player-1-A"); eq(p.side, "enemy"); eq(p.name, "Ana Smith")
end)

test("recap is stored with secrets replaced", function()
    setup()
    client({ player = PLAYER })
    _G.C_DeathRecap = { GetRecapEvents = function()
        return { { sourceGUID = "Player-1-A", sourceName = SECRET, amount = 50, spellId = 133 } }
    end }
    enterWorld(true)
    onEvent(nil, "PLAYER_REGEN_DISABLED")
    local enc = ns.Log:Open()
    eq(enc ~= nil, true, "open")
    now = now + 5
    onEvent(nil, "PLAYER_DEAD")
    local last = enc.events[#enc.events]
    eq(last.e, "PLAYER_DEAD")
    eq(last.recap[1].sourceName, "<secret>")
    eq(last.recap[1].sourceGUID, "Player-1-A")
    eq(last.recap[1].amount, 50)
    eq(enc.participants["Player-1-A"].side, "enemy")
    eq(enc.open, nil)
    eq(enc.pvp, true)
    eq(ns.Summary.Tallies(ns.Summary.GroupOf(enc))["Player-1-A"].deaths, 1)
end)

test("a player seen again updates the seen cache, not nests in it", function()
    setup()
    local ana = { guid = "Player-1-A", first = "Ana", last = "Smith", faction = "Horde" }
    client({ player = PLAYER, target = ana })
    enterWorld(true)
    onEvent(nil, "PLAYER_TARGET_CHANGED")
    ana.party, ana.combat = true, true
    onEvent(nil, "PLAYER_TARGET_CHANGED")
    onEvent(nil, "PLAYER_REGEN_DISABLED")
    local p = ns.Log:Open().participants["Player-1-A"]
    eq(p.side, "ally"); eq(p.inCombat, true)
    for k, v in pairs(p) do eq(type(v) ~= "table", true, "table field " .. tostring(k)) end
end)

test("tooltip text", function()
    setup()
    local t = { kills = 3, deaths = 5, assists = 1, lastFought = 0, lastZone = "Feralas" }
    local a, b = ns.Tooltip.Lines(t, 2 * 86400)
    eq(a, "K/D/A: 3/5/1")
    eq(b, "Last fought 2 days ago, Feralas")
    t.lastZone = "<secret>"
    local _, b2 = ns.Tooltip.Lines(t, 2 * 86400)
    eq(b2, "Last fought 2 days ago")
    t.lastZone = nil
    local _, b3 = ns.Tooltip.Lines(t, 2 * 86400)
    eq(b3, "Last fought 2 days ago")
end)

test("window payload text", function()
    setup()
    local wf = assert(loadfile("PvPLog/Window.lua"))
    _G.UISpecialFrames = {}
    wf("PvPLog", ns)
    local enc = { participants = { ["P-1"] = { name = "Bob Foe", class = "MAGE" } } }
    local recap = ns.Window.Payload(enc, { e = "PLAYER_DEAD", t = 1, recap = {
        { sourceGUID = "P-1", spellName = "Frostbolt", amount = 120 }, { sourceName = "Wolf", spellId = 5 }, { secret = true } } })
    eq(recap, "recap=Bob Foe (Frostbolt, 120); Wolf (spell 5); (secret)")
    local aura = ns.Window.Payload(enc, { e = "AURA", added = { { spell = 1, name = "Renew" }, { spell = 9 } }, removed = { 4, 5 } })
    eq(aura, "added=Renew, spell 9 removed=4, 5")
    eq(ns.Window.Clock(-75), "-1:15")
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
