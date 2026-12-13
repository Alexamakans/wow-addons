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
    _G.C_Timer = { After = function() end }
    local errors = {}
    _G.geterrorhandler = function() return function(err) errors[#errors + 1] = err end end
    _G.CreateFrame = function()
        return { RegisterEvent = function() end, Hide = function() end, SetShown = function() end,
            SetScript = function(_, name, fn) if name == "OnEvent" then onEvent = fn end end }
    end
    ns = {}
    for _, file in ipairs({ "Common", "Core", "Summary", "Log" }) do
        assert(loadfile("PvPLog/" .. file .. ".lua"))("PvPLog", ns)
    end
    -- The settings UI is the game's; the options window is covered by shared/tests.
    for _, m in ipairs({ "Begin", "Checkbox", "End" }) do ns.Options[m] = function() end end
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
    ns.Log:Resume(5000)
    eq(enc.open, nil)
    eq(enc.ended, enc.start + 7)
    ns.Log:Resume(5001)
    eq(enc.ended, enc.start + 7)
    eq(calls.closed, 1)
end)

test("late kill appends inside the window only", function()
    setup(); stubSummary(true)
    start(100, { zone = "Z", recorder = "A B", self = "P-1", seen = { G1 = { name = "En Emy", side = "enemy" } } })
    ns.Log:CombatEnded(110); ns.Log:Tick(126, 126)
    eq(ns.Log:Late(186, { e = "UNIT_DIED", guid = "G1" }), true)
    eq(#ns.db.encounters[1].events, 1)
    eq(ns.Log:Late(326, { e = "UNIT_DIED", guid = "G1" }), false)
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
