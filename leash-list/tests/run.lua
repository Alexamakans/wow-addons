-- luajit tests/run.lua (from leash-list/): leash timing, and tracking on stubbed nameplates.
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(got, want, msg)
    if got ~= want then
        error((msg and msg .. ": " or "") .. "expected " .. tostring(want) .. ", got " .. tostring(got), 2)
    end
end

local SECRET = setmetatable({}, { __lt = function() error("compared a secret") end,
    __le = function() error("compared a secret") end, __concat = function() error("joined a secret") end })

local ns, handlers, now, units, drawn, moving, instance, combat

local function rowsText(rows)
    local out = {}
    for _, r in ipairs(rows) do out[#out + 1] = r.name .. r.seconds .. (r.visible and "" or "-") end
    return table.concat(out, " ")
end

local function fire(event, ...) for _, fn in ipairs(handlers[event] or {}) do fn(...) end end

local function setup()
    now, units, drawn, moving, instance, combat, handlers = 100, {}, {}, false, false, true, {}
    ns = {
        settings = { enabled = true, maxRows = 10 },
        IsSecret = function(v) return v == SECRET end,
        On = function(event, fn) handlers[event] = handlers[event] or {}; table.insert(handlers[event], fn) end,
        OnLoaded = function(fn) fn() end,
        List = { Draw = function(rows) drawn = rows end, Layout = function() end },
    }
    _G.GetTime = function() return now end
    _G.IsPlayerMoving = function() return moving end
    _G.IsInInstance = function() return instance, instance and "party" or "none" end
    _G.InCombatLockdown = function() return combat end
    _G.UnitGUID = function(u) return units[u] and units[u].guid end
    _G.UnitName = function(u) return units[u].name end
    _G.UnitLevel = function(u) return units[u].level end
    _G.UnitIsPlayer = function(u) return units[u].player or false end
    _G.UnitIsDead = function(u) return units[u].dead or false end
    _G.UnitThreatSituation = function(_, u) return units[u].threat end
    _G.C_Spell = { IsSpellHarmful = function(id) return id == 133 end }
    _G.C_Timer = { NewTicker = function() return { Cancel = function() end } end }
    _G.C_NamePlate = { GetNamePlates = function()
        local list = {}
        for i = 1, 9 do
            local u = "nameplate" .. i
            if units[u] then list[#list + 1] = { UnitFrame = { unit = u } } end
        end
        return list
    end }
    for _, file in ipairs({ "Leash", "Track" }) do assert(loadfile("LeashList/" .. file .. ".lua"))("LeashList", ns) end
    fire("PLAYER_REGEN_DISABLED")
end
local function mob(i, name, extra)
    local m = { guid = "Creature-" .. name .. i, name = name, level = 10, threat = 3 }
    for k, v in pairs(extra or {}) do m[k] = v end
    units["nameplate" .. i] = m
    return m
end
local function seen() ns.Track.Update(); return rowsText(drawn) end

test("duration by level", function()
    setup()
    for level, want in pairs({ [1] = 11, [29] = 11, [30] = 12, [39] = 12, [40] = 13, [44] = 13, [45] = 14, [49] = 14, [50] = 15, [63] = 15, [-1] = 15 }) do
        eq(ns.Leash.Duration(level), want, "level " .. level)
    end
    eq(ns.Leash.Duration(nil), 15)
end)

test("what restarts the timer", function()
    setup()
    local r = ns.Leash.Restarts
    eq(r("WOUND", 1, nil), true, "melee")
    eq(r("WOUND", 4, 1), true, "a spell just cast")
    eq(r("WOUND", 4, 9), false, "a damage-over-time tick")
    eq(r("WOUND", 4, nil), false, "someone's spell, you never cast")
    eq(r("RESIST", 4, 9), true)
    for _, a in ipairs({ "MISS", "DODGE", "PARRY", "HEAL" }) do eq(r(a, 1, 0), false, a) end
    eq(ns.Leash.HitsYou("WOUND", 1, false), true)
    eq(ns.Leash.HitsYou("WOUND", 1, true), false, "running")
    eq(ns.Leash.HitsYou("WOUND", 4, false), false, "a spell")
    eq(ns.Leash.HitsYou("DODGE", 1, false), false)
end)

test("rows: longest first, same-named mobs apart, equal seconds in joining order", function()
    setup()
    mob(1, "Wolf"); mob(2, "Boss", { level = 60 }); mob(3, "Wolf")
    eq(seen(), "Boss15 Wolf11 Wolf11")
    now = 104.5
    eq(seen(), "Boss10.5 Wolf6.5 Wolf6.5", "tenths")
    now = 104.54
    eq(seen(), "Boss10.5 Wolf6.5 Wolf6.5", "rounded up")
    ns.settings.maxRows = 1
    eq(seen(), "Boss10.5")
end)

test("a hit restarts the mob and its pack, seen as target too, but not another pull", function()
    setup()
    mob(1, "Wolf"); mob(2, "Bear"); seen()
    now = 102; mob(3, "Boar"); seen()
    now = 106
    units.target = units.nameplate1
    fire("UNIT_COMBAT", "target", "WOUND", "", SECRET, 1)
    eq(seen(), "Wolf11 Bear11 Boar7")
    fire("UNIT_COMBAT", "nameplate3", "WOUND", "", SECRET, 1)
    now = 108
    fire("UNIT_COMBAT", "nameplate3", "WOUND", "", SECRET, 1)
    eq(seen(), "Boar11 Wolf9 Bear9")
    fire("UNIT_COMBAT", "nameplate1", "MISS", "", SECRET, 1)
    units.party1 = { guid = "Player-1", name = "Ana" }
    fire("UNIT_COMBAT", "party1", "WOUND", "", SECRET, 1)
    eq(seen(), "Boar11 Wolf9 Bear9", "a miss, and a hit on someone else")
end)

test("your harmful cast makes its spell damage count", function()
    setup(); mob(1, "Wolf"); seen(); now = 105
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 2050)
    fire("UNIT_COMBAT", "nameplate1", "WOUND", "", SECRET, 4)
    eq(seen(), "Wolf6", "a heal doesn't")
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 133)
    now = 106
    fire("UNIT_COMBAT", "nameplate1", "WOUND", "", SECRET, 4)
    eq(seen(), "Wolf11")
end)

test("being hit counts only while standing still", function()
    setup(); mob(1, "Wolf"); mob(2, "Idle", { threat = 0 }); seen(); now = 105; moving = true
    fire("UNIT_COMBAT", "player", "WOUND", "", SECRET, 1)
    eq(seen(), "Wolf6 Idle6")
    moving = false
    fire("UNIT_COMBAT", "player", "WOUND", "", SECRET, 1)
    eq(seen(), "Wolf11 Idle6", "only the one attacking you")
end)

test("out of range: kept dimmed, not restarted, gone at 0; visible stays at 0", function()
    setup(); mob(1, "Wolf"); mob(2, "Bear"); seen()
    units.nameplate1 = nil; now = 105
    fire("UNIT_COMBAT", "nameplate2", "WOUND", "", SECRET, 1)
    eq(seen(), "Bear11 Wolf6-")
    now = 120
    eq(seen(), "Bear0")
end)

test("a mob leaves when it gives up or dies, here or out of range", function()
    setup()
    local a, b = mob(1, "Wolf"), mob(2, "Bear")
    mob(3, "Boar"); seen()
    a.threat = nil; b.dead = true
    eq(seen(), "Boar11")
    units.nameplate3 = nil
    eq(seen(), "Boar11-")
    fire("UNIT_DIED", SECRET)
    fire("UNIT_DIED", "Creature-Boar3")
    eq(seen(), "")
end)

test("players, mobs not on you and hidden values are never listed", function()
    setup()
    mob(1, "Ana", { player = true }); mob(2, "Idle"); units.nameplate2.threat = nil
    mob(3, "Hidden", { guid = SECRET }); mob(4, "Unknown", { threat = SECRET })
    mob(5, "Skull", { level = SECRET })
    eq(seen(), "Skull15")
    units.nameplate5.threat = SECRET
    eq(seen(), "Skull15", "a listed mob stays while its threat is hidden")
end)

test("off out of combat, in instances and when disabled", function()
    setup(); mob(1, "Wolf")
    ns.Track.Refresh(); eq(rowsText(drawn), "Wolf11")
    combat = false; fire("PLAYER_REGEN_ENABLED"); eq(rowsText(drawn), "")
    fire("UNIT_COMBAT", "nameplate1", "WOUND", "", SECRET, 1); eq(rowsText(drawn), "")
    fire("PLAYER_REGEN_DISABLED"); eq(rowsText(drawn), "Wolf11", "starts before InCombatLockdown says so")
    combat = true; instance = true; ns.Track.Refresh(); eq(rowsText(drawn), "")
    instance = false; ns.settings.enabled = false; ns.Track.Refresh(); eq(rowsText(drawn), "")
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
