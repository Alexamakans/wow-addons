-- luajit tests/run.lua (from tracked-quest-map/): the map filter against a stubbed world map.
local passed, failed = 0, 0
local realPrint = print
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; realPrint("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(got, want, msg)
    if got ~= want then
        error((msg and msg .. " " or "") .. "expected " .. tostring(want) .. ", got " .. tostring(got), 2)
    end
end

local ns, game, menu, provider, pins

-- Quest 1 is watched, 2 isn't, 3 is super-tracked, 4 is focused in the quest log.
local function setup(opts)
    opts = opts or {}
    game = { watched = { [1] = true }, superTracked = 3, focused = 4 }
    pins = {}
    for id = 1, 5 do
        pins[id] = { id = id, shown = true,
            GetQuestID = function(self) return self.id end,
            SetShown = function(self, v) self.shown = v and true or false end }
    end
    _G.QuestDataProviderMixin = {
        RefreshAllData = function() for _, p in ipairs(pins) do p.shown = true end end,
    }
    provider = { RefreshAllData = QuestDataProviderMixin.RefreshAllData }
    -- Another provider whose methods error: the scan mustn't call them.
    local other = { GetPinTemplate = function() error("don't call me") end, RefreshAllData = function() end }
    menu = nil
    _G.WorldMapFrame = {
        dataProviders = (not opts.brokenMap) and { [provider] = true, [other] = true } or nil,
        WorldMapTrackingOptionsButton = (not opts.noMenu) and {} or nil,
        EnumeratePinsByTemplate = function(_, t)
            assert(t == "QuestPinTemplate")
            local i = 0
            return function() i = i + 1; return pins[i] end
        end,
        GetCanvasContainer = function() return {} end,
    }
    _G.C_QuestLog = { GetQuestWatchType = function(id) return game.watched[id] and 0 or nil end }
    _G.C_SuperTrack = { GetSuperTrackedQuestID = function() return game.superTracked end }
    _G.QuestMapFrame_GetFocusedQuestID = function() return game.focused end
    _G.hooksecurefunc = function(t, name, fn)
        local orig = t[name]
        t[name] = function(...) local r = orig(...); fn(...); return r end
    end
    _G.Menu = { ModifyMenu = function(tag, fn) menu = { tag = tag, fn = fn } end }
    _G.EventUtil = { ContinueOnAddOnLoaded = function(_, fn) fn() end }
    _G.CreateFrame = function()
        return setmetatable({ Text = setmetatable({}, { __index = function() return function() end end }) }, {
            __index = function(t, k)
                if k == "SetScript" then return function(self, n, f) rawset(self, n, f) end end
                if k == "SetChecked" then return function(self, v) rawset(self, "checked", v) end end
                if k == "GetChecked" then return function(self) return rawget(self, "checked") end end
                return function() end
            end })
    end
    _G.TrackedQuestMapSettings = opts.saved
    _G.print = function() end
    ns = {}
    local handler
    -- Common's event frame: capture its OnEvent to fire ADDON_LOADED.
    local cf = _G.CreateFrame
    _G.CreateFrame = function(...)
        local f = cf(...)
        rawset(f, "SetScript", function(self, n, fn) if n == "OnEvent" then handler = fn end; rawset(self, n, fn) end)
        return f
    end
    assert(loadfile("TrackedQuestMap/Common.lua"))("TrackedQuestMap", ns)
    _G.CreateFrame = cf
    assert(loadfile("TrackedQuestMap/Core.lua"))("TrackedQuestMap", ns)
    assert(loadfile("TrackedQuestMap/Map.lua"))("TrackedQuestMap", ns)
    handler(nil, "ADDON_LOADED", "TrackedQuestMap")
end

local function shown()
    local list = {}
    for _, p in ipairs(pins) do if p.shown then list[#list + 1] = p.id end end
    return table.concat(list, ",")
end

test("only tracked, super-tracked and focused quests show", function()
    setup()
    eq(shown(), "1,3,4")
end)

test("every map refresh filters again", function()
    setup()
    game.watched[2] = true
    provider:RefreshAllData()
    eq(shown(), "1,2,3,4")
    game.watched = {}; game.superTracked = nil; game.focused = nil
    provider:RefreshAllData()
    eq(shown(), "")
end)

test("the map's filter menu gets a checkbox that toggles it", function()
    setup()
    eq(menu.tag, "MENU_WORLD_MAP_TRACKING")
    local box
    local root = {
        CreateDivider = function() end,
        CreateCheckbox = function(_, label, isSelected, toggle)
            box = { label = label, isSelected = isSelected, toggle = toggle,
                SetOnEnter = function() end, SetOnLeave = function() end }
            return box
        end,
    }
    menu.fn(nil, root)
    eq(ns.Map.debug.menuCalls, 1); eq(ns.Map.debug.menuError, nil); eq(ns.Map.debug.hooked, 1)
    eq(box.label, "Only tracked quests")
    eq(box.isSelected(), true)
    box.toggle()
    eq(box.isSelected(), false)
    eq(shown(), "1,2,3,4,5", "filter off shows every pin")
    box.toggle()
    eq(shown(), "1,3,4")
end)

test("an install error is reported instead of swallowed", function()
    setup({ brokenMap = true })
    eq(ns.Map.debug.installed, true)
    assert(ns.Map.debug.installError, "error kept for /tqm debug")
end)

test("a menu error is reported instead of swallowed", function()
    setup()
    menu.fn(nil, { CreateDivider = function() error("no dividers") end })
    assert(ns.Map.debug.menuError:find("no dividers"))
end)

test("without the filter menu, a checkbox on the map toggles it", function()
    setup({ noMenu = true })
    eq(menu, nil)
    local cb = ns.Map.checkbox
    eq(cb.checked, true)
    cb.checked = false
    cb.OnClick(cb)
    eq(ns.settings.enabled, false)
    eq(shown(), "1,2,3,4,5")
end)

test("the setting is saved and restored", function()
    setup({ saved = { enabled = false, stale = 1 } })
    eq(ns.settings.stale, nil, "unknown keys pruned")
    eq(shown(), "1,2,3,4,5")
    ns.Map.SetEnabled(true)
    eq(TrackedQuestMapSettings.enabled, true)
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
