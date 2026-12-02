-- luajit tests/run.lua (from enemy-cursor/): the swap decision against a stub client.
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

local SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })
local FILES = { "Common", "Core", "Cursors", "Swap", "Hooks" }
local ns, game, calls

local function newFrame()
    local f = { scripts = {} }
    function f:SetScript(name, fn) self.scripts[name] = fn end
    function f:HookScript(name, fn) self.scripts[name] = fn end
    function f:RegisterEvent() return true end
    function f:Show() end
    function f:Hide() end
    function f:CreateAnimationGroup()
        local g = { anims = {} }
        function g:SetLooping() end
        function g:Play() self.playing = true end
        function g:CreateAnimation()
            local a = newFrame()
            function a:SetDuration() end
            table.insert(g.anims, a)
            return a
        end
        f.group = g
        return g
    end
    return f
end

local function setup()
    game = { units = { player = { player = true, faction = "Alliance" } } }
    calls = { set = {}, reset = 0 }
    _G.print = function() end
    _G.issecretvalue = function(v) return v == SECRET end
    _G.UnitIsPlayer = function(u) local x = game.units[u]; return x and x.player or false end
    _G.UnitFactionGroup = function(u) local x = game.units[u]; return x and x.faction end
    _G.UnitExists = function(u) return game.units[u] ~= nil end
    _G.Enum = { Cursormode = { AttackCursor = 4, InspectCursor = 7, AttackErrorCursor = 53 }, TooltipDataType = { Unit = 2 } }
    _G.SetCursorByMode = function(mode) table.insert(calls.set, mode); if game.onSet then game.onSet() end; return true end
    _G.SpellIsTargeting = function() return game.targeting == true end
    _G.GetCursorInfo = function() return game.holding end
    _G.SetCursor = function(path) table.insert(calls.set, path); return true end
    _G.CheckInteractDistance = function(_, index) return (game.distance or 0) <= ({ 9.9, 11.1, 9.9, 28 })[index] end
    _G.InCombatLockdown = function() return game.combat == true end
    game.cvars = { HardwareCursor = "1" }
    _G.GetCVar = function(name) return game.cvars[name] end
    _G.SetCVar = function(name, value) game.cvars[name] = tostring(value) end
    game.buttons, game.x, game.y = {}, 100, 100
    _G.IsMouseButtonDown = function(b) return game.buttons[b] == true end
    _G.GetCursorPosition = function() return game.x, game.y end
    _G.ResetCursor = function() calls.reset = calls.reset + 1 end
    _G.EnemyCursorSettings = nil
    local frames = {}
    _G.CreateFrame = function() local f = newFrame(); table.insert(frames, f); return f end
    _G.C_Timer = { NewTicker = function(_, fn) game.ticker = fn; return {} end }
    _G.GameTooltip = newFrame()
    _G.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) game.tooltipPost = fn end }
    ns = {}
    for _, file in ipairs(FILES) do
        assert(loadfile("EnemyCursor/" .. file .. ".lua"))("EnemyCursor", ns)
    end
    local events = frames[1].scripts.OnEvent
    ns.fire = function(event, ...) events(nil, event, ...) end
    ns.frames = frames
    ns.fire("ADDON_LOADED", "EnemyCursor")
end

local function hoverEnemy() game.units.mouseover = { player = true, faction = "Horde" } end

test("who counts as an enemy", function()
    setup()
    hoverEnemy()
    eq(ns.Swap.IsEnemy("mouseover"), true, "other faction")
    game.units.mouseover = { player = true, faction = "Alliance" }
    eq(ns.Swap.IsEnemy("mouseover"), false, "same faction")
    game.units.mouseover = { player = false, faction = "Horde" }
    eq(ns.Swap.IsEnemy("mouseover"), false, "NPC")
    game.units.mouseover = { player = true, faction = nil }
    eq(ns.Swap.IsEnemy("mouseover"), false, "no faction")
    game.units.mouseover = { player = true, faction = SECRET }
    eq(ns.Swap.IsEnemy("mouseover"), false, "secret faction")
    game.units.mouseover = nil
    eq(ns.Swap.IsEnemy("mouseover"), false, "nothing hovered")
end)

test("an enemy gets the chosen cursor, from enabled hooks only", function()
    setup()
    hoverEnemy()
    ns.Swap.Tick("hookOnUpdate")
    eq(#calls.set, 1)
    eq(calls.set[1], "Interface\\CURSOR\\Crosshairs", "Crosshairs by default")
    ns.settings.hookOnUpdate = false
    ns.Swap.Tick("hookOnUpdate")
    eq(#calls.set, 1, "hook turned off")
end)

test("leaving the enemy resets the cursor once", function()
    setup()
    hoverEnemy()
    ns.Swap.Tick("hookOnUpdate")
    game.units.mouseover = nil
    ns.Swap.Tick("hookOnUpdate")
    ns.Swap.Tick("hookTicker")
    eq(calls.reset, 1)
end)

test("turning it off while hovering resets once and stops", function()
    setup()
    hoverEnemy()
    ns.Swap.Tick("hookOnUpdate")
    ns.settings.enabled = false
    ns.Swap.Refresh()
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.reset, 1)
    eq(#calls.set, 1)
end)

test("an unknown saved cursor does nothing", function()
    setup()
    hoverEnemy()
    ns.settings.cursor = "NoSuchCursor"
    ns.Swap.Tick("hookOnUpdate")
    eq(#calls.set, 0)
end)

test("a cursor change fired while setting the cursor doesn't recurse", function()
    setup()
    hoverEnemy()
    game.onSet = function() ns.Swap.Tick("hookCursorChanged") end
    ns.Swap.Tick("hookOnUpdate")
    eq(#calls.set, 1)
end)

test("every cursor in the list is a known mode name", function()
    setup()
    local seen = {}
    for _, c in ipairs(ns.CURSORS) do
        assert(type(c.key) == "string", "key")
        assert(c.mode or c.path or c.custom, "how to set " .. c.key)
        if c.mode then assert(c.mode:match("Cursor$"), "mode " .. c.mode) end
        assert(type(c.label) == "string", "label")
        assert(not seen[c.key], "duplicate " .. c.key)
        seen[c.key] = true
    end
    assert(seen[ns.DEFAULTS.cursor], "default is listed")
    eq(#ns.CURSORS, 158, "91 modes, 33 images, 33 unable images, your image")
    assert(not seen.NoCursor and not seen.CustomCursor, "left out")
end)

test("every hook point sets the cursor", function()
    setup()
    hoverEnemy()
    ns.fire("CURSOR_CHANGED", false, 0, 0, 0)
    eq(#calls.set, 1, "CURSOR_CHANGED")
    ns.fire("UPDATE_MOUSEOVER_UNIT")
    eq(#calls.set, 2, "UPDATE_MOUSEOVER_UNIT")
    game.ticker()
    eq(#calls.set, 3, "ticker")
    game.tooltipPost(GameTooltip, {})
    GameTooltip.scripts.OnUpdate(GameTooltip, 0)
    eq(#calls.set, 5, "tooltip post-call and OnUpdate")
    local onUpdate, anim = 0, nil
    for _, f in ipairs(ns.frames) do
        if f.scripts.OnUpdate then onUpdate = onUpdate + 1; f.scripts.OnUpdate(f, 0) end
        if f.group then anim = f.group end
    end
    eq(onUpdate, 1, "one frame OnUpdate")
    assert(anim and anim.playing, "animation playing")
    anim.anims[1].scripts.OnUpdate(anim.anims[1], 0)
    eq(#calls.set, 7, "frame OnUpdate and animation")
end)

test("spell targeting or holding something keeps the game's cursor", function()
    setup()
    hoverEnemy()
    ns.Swap.Tick("hookOnUpdate")
    game.targeting = true
    ns.Swap.Tick("hookOnUpdate")
    eq(#calls.set, 1, "not set while targeting")
    eq(calls.reset, 1, "handed back once")
    game.targeting = false
    game.holding = "item"
    ns.Swap.Tick("hookOnUpdate")
    eq(#calls.set, 1, "not set while holding an item")
    game.holding = nil
    ns.Swap.Tick("hookOnUpdate")
    eq(#calls.set, 2, "back once empty-handed")
end)

test("the testing setting swaps over any unit", function()
    setup()
    game.units.mouseover = { player = false, faction = "Alliance" }
    ns.Swap.Tick("hookOnUpdate")
    eq(#calls.set, 0, "off: friendly NPC ignored")
    ns.settings.anyUnit = true
    ns.Swap.Tick("hookOnUpdate")
    eq(#calls.set, 1, "on: friendly NPC")
    game.units.mouseover = nil
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.reset, 1, "nothing hovered resets")
end)

test("image cursors are set by path", function()
    setup()
    hoverEnemy()
    ns.settings.cursor = "Gunner"
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.set[1], "Interface\\CURSOR\\Gunner", "game image")
    ns.settings.cursor = "custom"
    ns.settings.customPath = "Interface\\AddOns\\Mine\\Arrow"
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.set[2], "Interface\\AddOns\\Mine\\Arrow", "your image")
    ns.settings.customPath = "  "
    ns.Swap.Tick("hookOnUpdate")
    eq(#calls.set, 2, "no path, nothing set")
end)

test("image tiles the game doesn't have are hidden, with a safe fallback", function()
    setup()
    local gunner, axe, attack = ns.CURSOR_BY_KEY.Gunner, ns.CURSOR_BY_KEY.Axe, ns.CURSOR_BY_KEY.AttackCursor
    _G.GetFileIDFromPath = nil
    eq(ns.Available(axe), true, "no check: shown")
    _G.GetFileIDFromPath = function(path) if path:find("Gunner") then return 1 end end
    ns.ResetAvailability()
    eq(ns.Available(gunner), true, "file exists")
    eq(ns.Available(axe), false, "file missing")
    eq(ns.Available(attack), true, "modes always shown")
    _G.GetFileIDFromPath = function() return nil end
    ns.ResetAvailability()
    eq(ns.Available(axe), true, "check doesn't know Gunner either: unreliable, shown")
    _G.GetFileIDFromPath = function() error("boom") end
    ns.ResetAvailability()
    eq(ns.Available(axe), true, "check errors: shown")
end)

-- A frame that accepts any method; scripts are kept so tests can run them.
local function anyFrame()
    local f = { scripts = {} }
    function f:SetScript(name, fn) self.scripts[name] = fn end
    function f:IsShown() return self.shown end
    function f:Show() self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
    function f:Hide() self.shown = false end
    function f:HasFocus() return false end
    function f:GetText() return self.text end
    function f:SetText(t) self.text = t end
    return setmetatable(f, { __index = function() return function() return anyFrame() end end })
end

test("clicking any picker tile chooses it", function()
    setup()
    local made = {}
    _G.CreateFrame = function() local f = anyFrame(); table.insert(made, f); return f end
    _G.UIParent, _G.UISpecialFrames = anyFrame(), {}
    _G.ButtonFrameTemplate_HidePortrait = function() end
    _G.ButtonFrameTemplate_HideButtonBar = function() end
    _G.GetFileIDFromPath = nil
    assert(loadfile("EnemyCursor/Picker.lua"))("EnemyCursor", ns)
    ns.Picker.Show()
    for _, key in ipairs({ "Gunner", "custom", "InspectCursor" }) do
        local clicked
        for _, f in ipairs(made) do
            local c = rawget(f, "cursor")
            if c then assert(not c.unable, "can't tile listed: " .. c.key) end
            if c and c.key == key then f.scripts.OnClick(f); clicked = true end
        end
        assert(clicked, "tile for " .. key)
        eq(ns.settings.cursor, key)
    end
end)

test("out of range shows the chosen cursor's can't version", function()
    setup()
    ns.settings.cursor = "AttackCursor"
    hoverEnemy()
    game.distance = 20
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.set[1], 53, "Attack -> AttackError beyond 10 yards")
    ns.settings.cursor = "Gunner"
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.set[2], "Interface\\CURSOR\\UnableGunner", "image -> Unable image")
    ns.settings.cursor = "custom"
    ns.settings.customPath = "Interface\\AddOns\\Mine\\Arrow"
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.set[3], "Interface\\AddOns\\Mine\\Arrow", "your image has no can't version")
    ns.settings.cursor = "AttackCursor"
    game.distance = 5
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.set[4], 4, "in range: normal")
    game.distance = 20
    ns.settings.cantRange = 4
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.set[5], 4, "within the 28-yard choice: normal")
    ns.settings.cantRange = 0
    game.distance = 50
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.set[6], 4, "never")
    ns.settings.cantRange = 3
    game.combat = true
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.set[7], 4, "in combat: normal, not checked")
    game.combat = false
    _G.CheckInteractDistance = function() error("blocked") end
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.set[8], 4, "check errors: normal")
    _G.CheckInteractDistance = nil
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.set[9], 4, "no check: normal")
    _G.CheckInteractDistance = function() return false end
    _G.GetFileIDFromPath = function(path) if not path:find("Unable") then return 1 end end
    ns.ResetAvailability()
    ns.settings.cursor = "Gunner"
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.set[10], "Interface\\CURSOR\\Gunner", "no can't image in the game: normal image")
end)

test("the no-flicker option switches the hardware cursor", function()
    setup()
    ns.settings.noFlicker = true
    ns.Swap.ApplyCursorDrawing()
    eq(game.cvars.HardwareCursor, "0", "on: game draws the cursor")
    ns.settings.noFlicker = false
    ns.Swap.ApplyCursorDrawing()
    eq(game.cvars.HardwareCursor, "1", "off: hardware cursor back")
    game.cvars.HardwareCursor = nil
    ns.settings.noFlicker = true
    ns.Swap.ApplyCursorDrawing()
    eq(game.cvars.HardwareCursor, nil, "no such setting: left alone")
end)

test("a click keeps our cursor until the mouse moves", function()
    setup()
    ns.settings.cursor = "AttackCursor"
    hoverEnemy()
    ns.Swap.Tick("hookOnUpdate")
    game.units.mouseover = nil -- the game drops mouseover while a button is down
    game.buttons.LeftButton = true
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.reset, 0, "held")
    eq(calls.set[2], 4, "still ours while held")
    game.buttons.LeftButton = false
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.reset, 0, "released, mouse still")
    eq(calls.set[3], 4, "still ours after release")
    game.x = 120
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.reset, 1, "mouse moved: the game's again")
end)

test("a unit walking out from under a still mouse resets", function()
    setup()
    hoverEnemy()
    ns.Swap.Tick("hookOnUpdate")
    game.units.mouseover = nil
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.reset, 1)
end)

test("after a click the can't version seen last is kept", function()
    setup()
    ns.settings.cursor = "AttackCursor"
    hoverEnemy()
    game.distance = 20
    ns.Swap.Tick("hookOnUpdate")
    game.units.mouseover = nil
    game.buttons.RightButton = true
    ns.Swap.Tick("hookOnUpdate")
    eq(calls.set[2], 53, "still the can't version")
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
