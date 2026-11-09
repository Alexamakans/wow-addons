-- Offline tests for Gathering's tracking switcher. Run: luajit tests/run.lua (from repo root)
-- WoW APIs are stubbed; the real client is only needed for in-game checks.
local failures, passed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

-- Minimal stubs shared by all modules ------------------------------------------
local handlers = {}
local ns
local function freshNS()
    handlers = {}
    ns = {
        HERB = "herb", ORE = "ore", TREASURE = "treasure",
        TYPES = { "herb", "ore", "treasure" },
        TRACK_SPELL = { herb = 2383, ore = 2580, treasure = 2481 },
        settings = {
            switching = true, trackHerbs = true, trackOre = true, trackTreasure = true,
            interval = 5, onlyWhileMoving = false,
        },
        IsSecret = function() return false end,
        Print = function(msg) ns.printed[#ns.printed + 1] = msg end,
        Debug = function() end,
        On = function(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end,
        printed = {},
    }
    return ns
end

-- Tracking (against a simulated tracking API) --------------------------------------
local now, timers
local function setupTracking(opts)
    freshNS()
    now, timers = 0, {}
    -- Simulated client: herbs and ore exclude each other; treasure coexists unless opts.exclusive.
    local list = {
        { name = "Find Herbs", spellID = 2383, active = false },
        { name = "Find Minerals", spellID = 2580, active = false },
    }
    if not opts.noTreasure then list[3] = { name = "Find Treasure", spellID = 2481, active = false } end
    local sim = { list = list, calls = 0 }
    _G.C_Minimap = {
        GetNumTrackingTypes = function() return #list end,
        GetTrackingInfo = function(i) local e = list[i]; return { name = e.name, spellID = e.spellID, active = e.active, texture = 1, type = "spell", subType = 0 } end,
        SetTracking = function(i, on)
            sim.calls = sim.calls + 1
            if opts.refuse then return end
            if opts.exclusive or list[i].spellID ~= 2481 then
                for _, e in ipairs(list) do
                    if e.spellID ~= 2481 or opts.exclusive then e.active = false end
                end
            end
            list[i].active = on
        end,
    }
    _G.C_Spell = { GetSpellName = function() return nil end, GetSpellCooldown = function() return { isActive = false } end }
    _G.C_Timer = { After = function(d, fn) table.insert(timers, { at = now + d, fn = fn }) end }
    _G.GetTime = function() return now end
    _G.InCombatLockdown = function() return opts.combat or false end
    _G.UnitAffectingCombat = function() return opts.combat or false end
    _G.UnitIsDeadOrGhost = function() return false end
    _G.UnitOnTaxi = function() return false end
    _G.UnitCastingInfo = function() return nil end
    _G.UnitChannelInfo = function() return nil end
    _G.IsPlayerMoving = function() return true end
    _G.CreateFrame = function()
        local f = { propagate = false }
        function f:SetPropagateKeyboardInput(v) self.propagate = v end
        function f:GetPropagateKeyboardInput() return self.propagate end
        function f:SetScript(_, fn) self.onKey = fn end
        function f:EnableKeyboard() end
        sim.keyFrame = f
        return f
    end
    assert(loadfile("Gathering/Tracking.lua"))("Gathering", ns)
    return sim
end
local function advance(seconds)
    local target = now + seconds
    while now < target do
        now = now + 0.25
        for i = #timers, 1, -1 do
            local t = timers[i]
            if t.at <= now then table.remove(timers, i); t.fn() end
        end
        ns.Tracking:Tick()
    end
end
local function active(sim)
    local t = {}
    for _, e in ipairs(sim.list) do if e.active then t[#t + 1] = e.name end end
    return table.concat(t, ",")
end

test("alternates herbs and ore when no treasure", function()
    local sim = setupTracking({ noTreasure = true })
    advance(0.25); eq(active(sim), "Find Herbs")
    advance(4); eq(active(sim), "Find Herbs")
    advance(2); eq(active(sim), "Find Minerals")
    advance(5); eq(active(sim), "Find Herbs")
end)
test("treasure that coexists ends up kept on alongside the rotation", function()
    local sim = setupTracking({})
    advance(30)
    local scan = ns.Tracking:Scan()
    local _, rotation, keep = ns.Tracking:Plan(scan)
    eq(table.concat(rotation, ","), "herb,ore"); eq(table.concat(keep, ","), "treasure")
    eq(sim.list[3].active, true)
    advance(5.25)
    eq(sim.list[3].active, true)
    eq(sim.list[1].active ~= sim.list[2].active, true, "exactly one of herbs/ore")
end)
test("fully exclusive treasure stays in the rotation", function()
    local sim = setupTracking({ exclusive = true })
    advance(30)
    local _, rotation, keep = ns.Tracking:Plan(ns.Tracking:Scan())
    eq(#rotation, 3); eq(#keep, 0)
end)
test("excluded type is left out", function()
    local sim = setupTracking({ exclusive = true })
    ns.settings.trackTreasure = false
    advance(30)
    eq(sim.list[3].active, false)
end)
test("no switching in combat", function()
    local sim = setupTracking({ combat = true })
    advance(20)
    eq(sim.calls, 0)
end)
test("refused switches fall back to key presses, then stop", function()
    local sim = setupTracking({ refuse = true, noTreasure = true })
    advance(40)
    eq(ns.Tracking:Method(), "key")
    eq(sim.keyFrame.propagate, true, "keys must be passed through")
    local before = sim.calls
    advance(20)
    eq(sim.calls, before, "timer no longer switches in key mode")
    -- Key presses while moving drive it now; they are refused too, so it stops.
    for _ = 1, 10 do sim.keyFrame.onKey(); advance(6) end
    eq(ns.Tracking:Method(), "off")
end)
test("key press mode switches on key presses", function()
    local sim = setupTracking({ noTreasure = true })
    ns.Tracking._ForceMethodForTest("key")
    advance(10); eq(sim.calls, 0)
    sim.keyFrame.onKey(); eq(active(sim), "Find Herbs")
    advance(6); sim.keyFrame.onKey(); eq(active(sim), "Find Minerals")
    sim.keyFrame.onKey(); eq(active(sim), "Find Minerals", "interval respected")
end)
test("switching off stops everything", function()
    local sim = setupTracking({ noTreasure = true })
    ns.settings.switching = false
    advance(20)
    eq(sim.calls, 0)
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
