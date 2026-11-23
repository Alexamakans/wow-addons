-- Offline tests for EmoteWheel. Run: luajit tests/run.lua (from emote-wheel/)
-- The wedge maths, and KeyGuard against a stub game; the wheel itself needs the real client.
local failures, passed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

local ns = {}
assert(loadfile("EmoteWheel/Geometry.lua"))("EmoteWheel", ns)
local G = ns.Geometry

-- Saved wheels: Data.lua against a bare ns.
local dns = { MAX_EMOTES = 16, MAX_WHEELS = 4, DEFAULT_EMOTES = { "WAVE", "HELLO" },
    WHEEL_ACTIONS = { "EMOTEWHEEL_OPEN", "EMOTEWHEEL_OPEN2", "EMOTEWHEEL_OPEN3", "EMOTEWHEEL_OPEN4" },
    OnLoaded = function() end }
assert(loadfile("EmoteWheel/Data.lua"))("EmoteWheel", dns)

-- A stub game for KeyGuard: saved bindings, held keys and modifiers, combat.
local game, handlers
local function loadKeyGuard()
    game = { bindings = { ["SHIFT-BUTTON5"] = "EMOTEWHEEL_OPEN", BUTTON5 = "TOGGLEPINGLISTENER" },
        shift = false, ctrl = false, alt = false, down = {}, combat = false, saves = 0, frames = {} }
    handlers = {}
    _G.GetBindingKey = function(action)
        local keys = {}
        for k, a in pairs(game.bindings) do if a == action then keys[#keys + 1] = k end end
        -- A stable order: plain keys first, then by name.
        table.sort(keys, function(a, b)
            local pa, pb = not a:find("%-."), not b:find("%-.")
            if pa ~= pb then return pa end
            return a < b
        end)
        return unpack(keys)
    end
    _G.GetBindingAction = function(key) return game.bindings[key] or "" end
    _G.SetBinding = function(key, action) game.bindings[key] = action end
    _G.SaveBindings = function() game.saves = game.saves + 1 end
    _G.GetCurrentBindingSet = function() return 1 end
    _G.hooksecurefunc = function(name, fn)
        local orig = _G[name]
        _G[name] = function(...) orig(...); fn(...) end
    end
    _G.IsAltKeyDown = function() return game.alt end
    _G.IsControlKeyDown = function() return game.ctrl end
    _G.IsShiftKeyDown = function() return game.shift end
    _G.IsMouseButtonDown = function(b) return game.down[b] or false end
    _G.IsKeyDown = function(k) return game.down[k] or false end
    _G.InCombatLockdown = function() return game.combat end
    _G.CreateFrame = function()
        local f = { shown = true }
        function f:Hide() self.shown = false end
        function f:Show() self.shown = true end
        function f:SetScript(_, fn) self.update = fn end
        game.frames[#game.frames + 1] = f
        return f
    end
    ns.On = function(event, fn) handlers[event] = fn end
    ns.WHEEL_ACTIONS = { "EMOTEWHEEL_OPEN", "EMOTEWHEEL_OPEN2", "EMOTEWHEEL_OPEN3", "EMOTEWHEEL_OPEN4" }
    ns.data = { guards = {} }
    assert(loadfile("EmoteWheel/KeyGuard.lua"))("EmoteWheel", ns)
end
local function fire(event) handlers[event]() end
local function tick() for _, f in ipairs(game.frames) do if f.shown and f.update then f.update() end end end
loadKeyGuard()

test("wedge 1 is at the top, then clockwise", function()
    eq(G.WedgeAt(0, 100, 4, 30), 1, "up")
    eq(G.WedgeAt(100, 0, 4, 30), 2, "right")
    eq(G.WedgeAt(0, -100, 4, 30), 3, "down")
    eq(G.WedgeAt(-100, 0, 4, 30), 4, "left")
end)

test("wedge boundaries sit halfway between centres", function()
    -- 8 wedges, 45 degrees each: wedge 1 spans -22.5..22.5 degrees from up.
    local function wedge(deg) local x, y = G.Point(math.rad(deg), 100); return G.WedgeAt(x, y, 8, 30) end
    eq(wedge(22), 1); eq(wedge(23), 2); eq(wedge(-22), 1); eq(wedge(-23), 8); eq(wedge(338), 1)
end)

test("the centre cancels; one emote fills the ring", function()
    eq(G.WedgeAt(10, 10, 8, 30), nil)
    eq(G.WedgeAt(0, 0, 1, 30), nil)
    eq(G.WedgeAt(-50, -50, 1, 30), 1)
    eq(G.WedgeAt(50, 0, 16, 30), 5)
end)

test("wedge centres map back to their wedge", function()
    for n = 1, 16 do
        for i = 1, n do
            local x, y = G.Point(G.WedgeAngle(i, n), 100)
            eq(G.WedgeAt(x, y, n, 30), i, n .. " wedges, #" .. i)
        end
    end
end)

test("key guard: the plain key and its modifiers", function()
    local base, held = ns.KeyGuard.Split("SHIFT-BUTTON5")
    eq(base, "BUTTON5"); eq(held.SHIFT, true); eq(held.CTRL, nil)
    base, held = ns.KeyGuard.Split("CTRL-SHIFT-F")
    eq(base, "F"); eq(held.CTRL and held.SHIFT, true)
    eq(ns.KeyGuard.Split("SHIFT--"), "-", "the minus key")
    eq(ns.KeyGuard.Split("BUTTON5"), nil, "no modifier")
    eq(ns.KeyGuard.Split(nil), nil)
end)

test("key guard: the ping is off Mouse5 only while Shift is held", function()
    loadKeyGuard()
    eq(ns.KeyGuard.Conflict(1), "BUTTON5", "clash before Fix")
    ns.KeyGuard.Fix(1)
    eq(ns.KeyGuard.Conflict(1), nil, "no clash after Fix")
    eq(game.bindings.BUTTON5, "TOGGLEPINGLISTENER", "saved binding kept")
    game.shift = true; fire("MODIFIER_STATE_CHANGED")
    eq(game.bindings.BUTTON5, nil, "lifted while Shift is held")
    eq(ns.KeyGuard.Guarded(1), "TOGGLEPINGLISTENER", "still guarded while lifted")
    game.shift = false; tick() -- no MODIFIER_STATE_CHANGED: alt-tabbed away, say
    eq(game.bindings.BUTTON5, "TOGGLEPINGLISTENER", "back once Shift is up")
    eq(game.saves, 0, "never saved")
end)

test("key guard: never lifted mid-ping, in combat, or left lifted in combat", function()
    loadKeyGuard(); ns.KeyGuard.Fix(1)
    game.down.Button5 = true; game.shift = true; fire("MODIFIER_STATE_CHANGED")
    eq(game.bindings.BUTTON5, "TOGGLEPINGLISTENER", "Mouse5 already held")
    game.down.Button5 = false; game.shift = false; fire("MODIFIER_STATE_CHANGED")
    game.combat = true; game.shift = true; fire("MODIFIER_STATE_CHANGED")
    eq(game.bindings.BUTTON5, "TOGGLEPINGLISTENER", "in combat")
    game.combat = false; fire("MODIFIER_STATE_CHANGED")
    eq(game.bindings.BUTTON5, nil, "lifted")
    fire("PLAYER_REGEN_DISABLED") -- before lockdown
    eq(game.bindings.BUTTON5, "TOGGLEPINGLISTENER", "back on entering combat")
end)

test("key guard: a save while lifted is repaired", function()
    loadKeyGuard(); ns.KeyGuard.Fix(1)
    game.shift = true; fire("MODIFIER_STATE_CHANGED")
    SaveBindings(1) -- something else saves now
    game.shift = false; tick()
    eq(game.bindings.BUTTON5, "TOGGLEPINGLISTENER")
    eq(game.saves, 2, "saved again with the ping")
end)

test("key guard: login puts back what an older Fix or a crash took away", function()
    loadKeyGuard()
    game.bindings.BUTTON5 = nil
    ns.data.moved = { key = "BUTTON5", action = "TOGGLEPINGLISTENER" }
    fire("PLAYER_LOGIN")
    eq(game.bindings.BUTTON5, "TOGGLEPINGLISTENER", "older Fix undone")
    eq(game.saves, 1)
    eq(ns.data.moved, nil)
    eq(ns.KeyGuard.Guarded(1), "TOGGLEPINGLISTENER", "and guarded instead")
    eq(ns.data.guards.BUTTON5, "TOGGLEPINGLISTENER")
end)

test("key guard: Shift and Ctrl wheels on one plain key", function()
    loadKeyGuard(); game.bindings["CTRL-BUTTON5"] = "EMOTEWHEEL_OPEN2"
    eq(ns.KeyGuard.Conflict(2), "BUTTON5"); ns.KeyGuard.Fix(2)
    eq(ns.KeyGuard.Conflict(1), nil, "same guard covers wheel 1")
    game.ctrl = true; fire("MODIFIER_STATE_CHANGED"); eq(game.bindings.BUTTON5, nil, "lifted on Ctrl")
    game.ctrl = false; game.shift = true; tick(); eq(game.bindings.BUTTON5, nil, "kept across Ctrl to Shift")
    game.shift = false; tick(); eq(game.bindings.BUTTON5, "TOGGLEPINGLISTENER")
    local ok, shared = ns.KeyGuard.Undo(1); eq(ok, true); eq(shared, true)
    eq(ns.KeyGuard.Guarded(2), "TOGGLEPINGLISTENER", "wheel 2 still guarded")
    game.bindings["SHIFT-BUTTON5"] = nil; ok, shared = ns.KeyGuard.Undo(2); eq(shared, false)
    eq(ns.KeyGuard.Guarded(2), nil)
end)
test("key guard: Alt isn't a wheel key, so it doesn't lift", function()
    loadKeyGuard(); ns.KeyGuard.Fix(1)
    game.alt = true; fire("MODIFIER_STATE_CHANGED"); eq(game.bindings.BUTTON5, "TOGGLEPINGLISTENER")
end)
test("key guard: a wheel's second key is seen", function()
    loadKeyGuard(); game.bindings["SHIFT-BUTTON5"] = nil
    game.bindings.F7 = "EMOTEWHEEL_OPEN"; game.bindings["SHIFT-BUTTON5"] = "EMOTEWHEEL_OPEN"
    eq(ns.KeyGuard.Conflict(1), "BUTTON5")
end)
test("key guard: the opening key is the one whose modifiers are held", function()
    loadKeyGuard(); game.bindings.F7 = "EMOTEWHEEL_OPEN"
    game.shift = true; eq(ns.KeyGuard.OpeningKey(1), "SHIFT-BUTTON5")
    game.shift = false; eq(ns.KeyGuard.OpeningKey(1), "F7")
end)
test("key guard: of two keys with the same modifiers, the one held opens", function()
    loadKeyGuard(); game.bindings["SHIFT-F"] = "EMOTEWHEEL_OPEN"
    game.shift = true; game.down.F = true; eq(ns.KeyGuard.OpeningKey(1), "SHIFT-F")
end)

test("data: old saved format migrates", function()
    local ns = dns
    local acc = { emotes = { "WAVE", "POKE" }, guard = { key = "BUTTON5", action = "TOGGLEPINGLISTENER" } }
    ns.Data.Load(acc, {})
    eq(acc.wheels[1].name, "Emotes"); eq(acc.wheels[1].slices[2].emote, "POKE")
    eq(acc.guards.BUTTON5, "TOGGLEPINGLISTENER"); eq(acc.emotes, nil); eq(acc.guard, nil)
    ns.Data.Migrate(acc); eq(#acc.wheels[1].slices, 2, "idempotent")
end)
test("data: an empty old list stays empty; no data gets defaults", function()
    local ns = dns
    local acc = { emotes = {} }; ns.Data.Migrate(acc); eq(#acc.wheels[1].slices, 0)
    acc = {}; ns.Data.Migrate(acc); eq(acc.wheels[1].slices[1].emote, "WAVE")
end)
test("data: slots keep their place; labels follow", function()
    local ns = dns
    local acc = {}; ns.Data.Load(acc, {})
    eq(ns.Data.Add(), 2); eq(ns.Data.Add(), 3)
    ns.Data.Delete(2)
    eq(ns.Data.Get(3).name, "Wheel 3", "wheel 3 didn't move")
    eq(BINDING_NAME_EMOTEWHEEL_OPEN2, "Emote wheel: (none) 2")
    eq(ns.Data.Add(), 2, "gap filled"); eq(ns.Data.Add(), 4); eq(ns.Data.Add(), nil, "full")
    eq(ns.Data.Rename(1, "  RP lines "), true); eq(BINDING_NAME_EMOTEWHEEL_OPEN, "Emote wheel: RP lines")
    eq(ns.Data.Rename(1, "   "), false); eq(ns.Data.Rename(1, ("x"):rep(25)), false)
    eq(ns.Data.Rename(1, ("\195\169"):rep(24)), true, "24 accented letters")
end)
test("data: character-specific wheels copy, switch and keep", function()
    local ns = dns
    local acc, char = {}, {}; ns.Data.Load(acc, char)
    ns.Data.Add() -- account: 1, 2
    ns.Data.SetCharacterSpecific(true)
    ns.Data.Delete(2); ns.Data.Rename(1, "Mine")
    eq(acc.wheels[2].name, "Wheel 2", "account untouched"); eq(ns.Data.Get(2), nil)
    eq(BINDING_NAME_EMOTEWHEEL_OPEN, "Emote wheel: Mine")
    ns.Data.SetCharacterSpecific(false); eq(ns.Data.Get(1).name, "Emotes")
    eq(BINDING_NAME_EMOTEWHEEL_OPEN2, "Emote wheel: Wheel 2")
    ns.Data.SetCharacterSpecific(true); eq(ns.Data.Get(1).name, "Mine", "copy kept")
end)

test("slices: labels and shortening", function()
    local sns = { Emotes = { Label = function(t) return t end } }
    assert(loadfile("EmoteWheel/Slices.lua"))("EmoteWheel", sns)
    local S = sns.Slices
    eq(S.Short("Well met"), "Well met")
    eq(S.Short("Well met, traveller."), "Well met, t...")
    eq(S.Short("Well met traveller", 12), "Well met...", "trailing space trimmed")
    eq(S.Short("ééééééééééé", 14):find("\195$"), nil, "no half character")
    eq(S.Label({ chat = "SAY", text = "Well met, traveller.", name = "Greet" }), "Greet")
    eq(S.Label({ chat = "SAY", text = "Hi", name = "" }), "Hi")
    eq(S.FullText({ chat = "YELL", text = "For the Alliance!" }), "/yell For the Alliance!")
    eq(S.Clean("  hi  "), "hi"); eq(S.Clean("   "), nil); eq(#S.Clean(("a"):rep(300)), 255)
    eq(S.NeedsKeyPress({ chat = "EMOTE", text = "x" }), false)
    eq(S.NeedsKeyPress({ chat = "SAY", text = "x" }), true)
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
