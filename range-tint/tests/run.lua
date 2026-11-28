-- luajit tests/run.lua (from range-tint/): tints against stubbed action buttons.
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
local ns, game, buttons

-- A button whose UpdateUsable colours the icon as the game's does.
local function newButton(action)
    local b = { action = action, visible = true }
    b.icon = { SetVertexColor = function(self, r, g, b2) self.color = ("%.2f %.2f %.2f"):format(r, g, b2) end }
    function b:IsVisible() return self.visible end
    function b:UpdateUsable()
        if game.usable[self.action] == false then self.icon:SetVertexColor(0.4, 0.4, 0.4)
        else self.icon:SetVertexColor(1, 1, 1) end
    end
    b:UpdateUsable()
    return b
end

local WHITE, GREY, RED = "1.00 1.00 1.00", "0.40 0.40 0.40", "0.90 0.10 0.10"

local function setup()
    game = { target = true, inRange = {}, usable = {} }
    buttons = {}
    for slot = 1, 4 do buttons[slot] = newButton(slot) end
    _G.print = function() end
    _G.issecretvalue = function(v) return v == SECRET end
    _G.hooksecurefunc = function(t, name, fn)
        local orig = t[name]
        t[name] = function(...) orig(...); fn(...) end
    end
    _G.ActionBarButtonEventsFrame = { frames = buttons }
    -- As Blizzard's: slot -> its buttons; unregistering stops that slot's events.
    local actions = {}
    for slot, b in ipairs(buttons) do actions[slot] = { [b] = b } end
    _G.ActionBarButtonRangeCheckFrame = { actions = actions,
        UnregisterFrame = function(self, action, frame) self.actions[action][frame] = nil end }
    _G.HasAction = function(a) return a <= 4 end
    _G.UnitExists = function() return game.target end
    _G.C_ActionBar = { IsActionInRange = function(a) return game.inRange[a] end }
    _G.RangeTintSettings = nil
    _G.LibStub = nil
    local onEvent
    _G.CreateFrame = function()
        return { RegisterEvent = function() end, Hide = function() end, SetShown = function() end,
            SetScript = function(_, name, fn) if name == "OnEvent" then onEvent = fn end end }
    end
    ns = {}
    for _, file in ipairs({ "Common", "Core", "Range" }) do
        assert(loadfile("RangeTint/" .. file .. ".lua"))("RangeTint", ns)
    end
    ns.fire = function(event, ...) onEvent(nil, event, ...) end
    ns.fire("ADDON_LOADED", "RangeTint")
    ns.fire("PLAYER_LOGIN")
end

test("only out-of-range actions are tinted", function()
    setup()
    game.inRange = { [1] = false, [2] = true, [3] = nil, [4] = SECRET }
    ns.Range.Update()
    eq(buttons[1].icon.color, RED, "out of range")
    eq(buttons[2].icon.color, WHITE, "in range")
    eq(buttons[3].icon.color, WHITE, "no range")
    eq(buttons[4].icon.color, WHITE, "hidden answer")
end)

test("back in range restores the game's colour", function()
    setup()
    game.usable[1] = false
    game.inRange[1] = false
    ns.Range.Update()
    eq(buttons[1].icon.color, RED)
    game.inRange[1] = true
    ns.Range.Update()
    eq(buttons[1].icon.color, GREY, "unusable grey again")
end)

test("the tint survives the game recolouring the icon", function()
    setup()
    game.inRange[1] = false
    ns.Range.Update()
    buttons[1]:UpdateUsable()
    eq(buttons[1].icon.color, RED)
end)

test("no target, or turned off, clears the tint", function()
    setup()
    game.inRange[1] = false
    ns.Range.Update()
    game.target = false
    ns.fire("PLAYER_TARGET_CHANGED")
    eq(buttons[1].icon.color, WHITE, "no target")
    game.target = true
    ns.fire("PLAYER_TARGET_CHANGED")
    eq(buttons[1].icon.color, RED, "target again")
    ns.settings.enabled = false
    ns.Range.Refresh()
    eq(buttons[1].icon.color, WHITE, "off")
end)

test("the range event tints at once and beats a lagging IsActionInRange", function()
    setup()
    game.inRange[1] = true -- IsActionInRange hasn't caught up yet
    ns.fire("ACTION_RANGE_CHECK_UPDATE", 1, false, true)
    eq(buttons[1].icon.color, RED, "tinted on the event")
    ns.Range.Update()
    eq(buttons[1].icon.color, RED, "a poll doesn't undo it")
    eq(buttons[2].icon.color, WHITE, "other slots untouched")
    ns.fire("ACTION_RANGE_CHECK_UPDATE", 1, true, true)
    eq(buttons[1].icon.color, WHITE, "back in range")
end)

test("an unchecked slot falls back to IsActionInRange", function()
    setup()
    ns.fire("ACTION_RANGE_CHECK_UPDATE", 1, false, true)
    ns.fire("ACTION_RANGE_CHECK_UPDATE", 1, false, false)
    ns.Range.Update()
    eq(buttons[1].icon.color, WHITE, "checksRange false")
    ns.fire("ACTION_RANGE_CHECK_UPDATE", 2, false, true)
    ActionBarButtonRangeCheckFrame:UnregisterFrame(2, buttons[2])
    ns.Range.Update()
    eq(buttons[2].icon.color, WHITE, "range check turned off")
end)

test("a LibActionButton button is tinted and untinted", function()
    setup()
    local lab = { action = 0, visible = true, inRange = false }
    function lab:IsVisible() return self.visible end
    function lab:IsInRange() return self.inRange end
    function lab:UpdateAction() self.icon:SetVertexColor(1, 1, 1) end
    lab.icon = { SetVertexColor = function(self, r, g, b2) self.color = ("%.2f %.2f %.2f"):format(r, g, b2) end }
    _G.LibStub = function(name) if name == "LibActionButton-1.0" then return { buttonRegistry = { [lab] = true } } end end
    ns.Range.Update()
    eq(lab.icon.color, RED, "out of range")
    lab.icon:SetVertexColor(1, 1, 1) -- the library repaints
    eq(lab.icon.color, RED, "survives a repaint")
    lab.inRange = true
    ns.Range.Update()
    eq(lab.icon.color, WHITE, "back in range")
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
