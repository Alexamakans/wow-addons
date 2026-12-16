-- Offline tests for TrainerPlan. Run: luajit tests/run.lua (from trainer-plan/)
-- WoW APIs are stubbed; the real client is only needed for in-game checks.
local failures, passed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

-- Simulated client ----------------------------------------------------------------
local ns, handlers, game, timers

local function fire(event, ...)
    for _, fn in ipairs(handlers[event] or {}) do fn(...) end
end

-- A mage trainer. kind follows the trainer's own view for a level-10 mage.
local MAGE = {
    { name = "Frostbolt", rank = "Rank 1", level = 4, cost = 100, kind = "used", id = 116 },
    { name = "Frostbolt", rank = "Rank 2", level = 8, cost = 200, kind = "available", id = 205 },
    { name = "Frost Nova", rank = "Rank 1", level = 10, cost = 300, kind = "available", id = 122 },
    { name = "Blink", rank = "", level = 20, cost = 2000, kind = "unavailable", id = 1953 },
    { name = "Fireball", rank = "Rank 5", level = 24, cost = 5000, kind = "unavailable", id = 8400 },
    { name = "Fire Ward", rank = "Rank 1", level = 20, cost = 1800, kind = "unavailable", id = nil },
}

local function setup(opts)
    opts = opts or {}
    handlers, timers = {}, {}
    game = {
        class = opts.class or "MAGE",
        race = opts.race or "Human",
        level = opts.level or 10,
        known = opts.known or { [116] = true },
        services = opts.services or MAGE,
        open = opts.open ~= false,
        filters = { available = true, unavailable = false, used = false },
        tradeskill = opts.tradeskill or false,
    }
    ns = {
        settings = { announce = true },
        data = opts.data or {},
        IsSecret = function() return false end,
        Print = function(msg) ns.printed[#ns.printed + 1] = msg end,
        On = function(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end,
        OnLoaded = function(fn) handlers.loaded = handlers.loaded or {}; table.insert(handlers.loaded, fn) end,
        Class = function() return game.class end,
        Key = function(s) return s.name .. "|" .. (s.rank or "") end,
        Race = function() return game.race end,
        CostText = function(c) return c > 0 and GetMoneyString(c) or "Free" end,
        ShowServiceTooltip = function(owner, s) ns.tooltip = { owner = owner, service = s } end,
        printed = {},
    }
    -- The trainer lists only services whose kind passes the filters.
    local function visible()
        local list = {}
        if not game.open then return list end
        for _, s in ipairs(game.services) do
            if game.filters[s.kind] then list[#list + 1] = s end
        end
        return list
    end
    _G.UnitClass = function() return "Mage", game.class end
    _G.UnitLevel = function() return game.level end
    _G.IsTradeskillTrainer = function() return game.tradeskill end
    _G.Enum = { TrainerType = { General = 0 } }
    _G.C_Trainer = { GetTrainerType = function() return 0 end }
    _G.GetTrainerServiceTypeFilter = function(f) return game.filters[f] end
    _G.SetTrainerServiceTypeFilter = function(f, on) game.filters[f] = on and true or false end
    _G.GetTrainerServiceStepIndex = function() return nil end
    _G.GetNumTrainerServices = function() return #visible() end
    _G.GetTrainerServiceInfo = function(i) local s = visible()[i]; return s.name, s.kind, 0, s.level, s.rank end
    _G.GetTrainerServiceCost = function(i) return visible()[i].cost end
    _G.C_TooltipInfo = { GetTrainerService = function(i) local s = visible()[i]; return s.id and { id = s.id } or {} end }
    _G.C_Spell = { GetSpellName = function(id)
        for _, s in ipairs(MAGE) do if s.id == id then return s.name end end
    end }
    _G.C_SpellBook = { IsSpellKnown = function(id) return game.known[id] or false end }
    _G.C_Timer = { After = function(_, fn) table.insert(timers, fn) end }
    _G.GetMoneyString = function(c) return c .. "c" end
    _G.time = os.time
    assert(loadfile("TrainerPlan/Scanner.lua"))("TrainerPlan", ns)
    assert(loadfile("TrainerPlan/Plan.lua"))("TrainerPlan", ns)
end

local function runTimers()
    while #timers > 0 do table.remove(timers, 1)() end
end
local function visit()
    fire("TRAINER_SHOW")
    runTimers()
end
local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
local function withExtra(extra)
    local list = {}
    for _, s in ipairs(MAGE) do list[#list + 1] = s end
    list[#list + 1] = extra
    return list
end

-- Tests -------------------------------------------------------------------------------

test("visiting the trainer saves every service, whatever the filters", function()
    setup({})
    visit()
    eq(count(ns.data.MAGE.services), 6)
    eq(ns.data.MAGE.services["Blink|"].level, 20)
    eq(ns.data.MAGE.services["Frostbolt|Rank 2"].spellID, 205)
    eq(ns.data.MAGE.services["Fire Ward|Rank 1"].spellID, nil)
    eq(#ns.printed, 1)
end)
test("trainer filters are put back after the scan", function()
    setup({})
    visit()
    eq(game.filters.available, true); eq(game.filters.unavailable, false); eq(game.filters.used, false)
end)
test("weapon masters and profession trainers are ignored", function()
    setup({ services = { { name = "Swords", rank = "", level = 1, cost = 1000, kind = "available" } } })
    visit()
    eq(ns.data.MAGE, nil)
    -- A weapon master with a skill past level 10 (Polearms at 20) doesn't
    -- replace the class trainer's spells either.
    local data = {}
    setup({ data = data })
    visit()
    setup({ data = data, services = {
        { name = "One-Handed Swords", rank = "", level = 0, cost = 1000, kind = "available", id = 201 },
        { name = "Polearms", rank = "", level = 20, cost = 10000, kind = "unavailable", id = 200 },
    } })
    visit()
    eq(count(ns.data.MAGE.services), 6, "class spells kept")
    eq(ns.data.MAGE.services["Polearms|"], nil)
    setup({ tradeskill = true })
    visit()
    eq(ns.data.MAGE, nil)
end)
test("a visitor who knows a spell doesn't wipe its level (the trainer says 0)", function()
    local data = {}
    setup({ data = data })
    visit()
    eq(data.MAGE.services["Blink|"].level, 20)
    -- A level-60 mage who knows Blink: the trainer reports level 0 for it.
    local services = {}
    for _, s in ipairs(MAGE) do
        local copy = {}
        for k, v in pairs(s) do copy[k] = v end
        if copy.name == "Blink" then copy.level, copy.kind = 0, "used" end
        services[#services + 1] = copy
    end
    setup({ data = data, services = services, level = 60 })
    visit()
    eq(data.MAGE.services["Blink|"].level, 20)
end)
test("spells with an unknown level aren't listed to train now", function()
    local services = { { name = "Frostbolt", rank = "Rank 2", level = 0, cost = 200, kind = "used", id = 205 } }
    local data = {}
    setup({ data = data, services = services, level = 60, known = { [205] = true } })
    visit()
    eq(data.MAGE.services["Frostbolt|Rank 2"].level, 0)
    setup({ data = data, level = 5, known = {} })
    eq(#ns.Plan.TrainNow(ns.Plan.Services(), 5), 0)
    eq(ns.Plan.Levels(0, 0)[1]:find("Level unknown") ~= nil, true)
end)
test("weapon skills saved by older versions are dropped on load", function()
    local data = {
        PALADIN = { services = { ["Polearms|"] = { name = "Polearms", level = 20, cost = 10000 } } },
        MAGE = { services = { ["Frostbolt|Rank 1"] = { name = "Frostbolt", rank = "Rank 1", level = 4, cost = 100 } } },
    }
    setup({ data = data })
    fire("loaded")
    eq(data.PALADIN, nil)
    eq(data.MAGE.services["Frostbolt|Rank 1"].level, 4, "class data kept")
end)
test("an empty list is retried, then given up", function()
    setup({ open = false })
    visit()
    eq(ns.data.MAGE, nil)
end)
test("a new spell on a later visit is added", function()
    setup({})
    visit()
    game.services = withExtra({ name = "Racial Thing", rank = "Rank 1", level = 20, cost = 1, kind = "unavailable" })
    visit()
    eq(count(ns.data.MAGE.services), 7)
    eq(ns.printed[2], "added 1 new Mage spells.")
end)
local function names()
    local t = {}
    for _, s in ipairs(ns.Plan.Services()) do t[#t + 1] = ns.Plan.Label(s) end
    return table.concat(t, ",")
end
local HUMAN_ONLY = { name = "Human Thing", rank = "", level = 10, cost = 1, kind = "available" }
local DWARF_ONLY = { name = "Dwarf Thing", rank = "", level = 10, cost = 1, kind = "available" }

test("a spell the trainer no longer teaches is removed", function()
    setup({})
    visit()
    game.services = { MAGE[1], MAGE[2], MAGE[3], MAGE[4], MAGE[5] } -- Fire Ward gone
    visit()
    eq(ns.data.MAGE.services["Fire Ward|Rank 1"], nil)
    eq(ns.printed[2], "removed 1 Mage spells the trainer no longer teaches.")
end)
test("race-only spells show only to that race", function()
    setup({ services = withExtra(HUMAN_ONLY) })
    visit()
    game.race, game.services = "Dwarf", withExtra(DWARF_ONLY)
    visit()
    eq(count(ns.data.MAGE.services), 8)
    local dwarf = names()
    eq(dwarf:find("Dwarf Thing") ~= nil, true); eq(dwarf:find("Human Thing"), nil)
    game.race = "Human"
    local human = names()
    eq(human:find("Human Thing") ~= nil, true); eq(human:find("Dwarf Thing"), nil)
    game.race = "Gnome" -- hasn't visited: only spells every visiting race was taught
    local gnome = names()
    eq(gnome:find("Thing"), nil); eq(#ns.Plan.Services(), 6)
    eq(ns.Plan.RaceVisited(), false)
end)
test("a race's rescan only takes spells away from that race", function()
    setup({ services = withExtra(HUMAN_ONLY) })
    visit()
    game.race, game.services = "Dwarf", withExtra(DWARF_ONLY)
    visit()
    game.services = MAGE -- dwarf trainer stops teaching Dwarf Thing
    visit()
    eq(ns.data.MAGE.services["Dwarf Thing|"], nil)
    eq(ns.data.MAGE.services["Human Thing|"].races.Human, true, "human spell kept")
    eq(ns.data.MAGE.services["Blink|"].races.Dwarf, true)
end)
test("spells saved before races were tracked are dropped if unlisted", function()
    setup({ data = { MAGE = { services = {
        ["Old Spell|"] = { name = "Old Spell", level = 30, cost = 1 },
        ["Blink|"] = { name = "Blink", level = 20, cost = 2000 },
    } } } })
    visit()
    eq(ns.data.MAGE.services["Old Spell|"], nil)
    eq(ns.data.MAGE.services["Blink|"].races.Human, true)
end)
test("a rescan without a spell ID keeps the saved one", function()
    setup({})
    visit()
    _G.C_TooltipInfo.GetTrainerService = function() return nil end
    visit()
    eq(ns.data.MAGE.services["Frostbolt|Rank 2"].spellID, 205)
end)
test("data is per class", function()
    setup({})
    visit()
    game.class = "WARRIOR"
    eq(ns.Plan.Services(), nil)
end)
test("summary: what to train now, then the next levels", function()
    setup({})
    visit()
    local lines = ns.Plan.Summary(10)
    eq(lines[1], "|cff7fd47fTrain now:|r Frostbolt (Rank 2), Frost Nova (Rank 1) — 500c")
    eq(lines[2], "|cffffd27fLevel 20:|r Blink, Fire Ward (Rank 1) — 3800c")
    eq(lines[3], "|cffffd27fLevel 24:|r Fireball (Rank 5) — 5000c")
    eq(#lines, 3)
end)
test("known spells are left out of the summary and greyed in level lists", function()
    setup({ known = { [116] = true, [205] = true, [122] = true } })
    visit()
    eq(ns.Plan.Summary(10)[1], "|cffffd27fLevel 20:|r Blink, Fire Ward (Rank 1) — 3800c")
    eq(ns.Plan.Levels(4, 4)[1], "|cffffd27fLevel 4:|r |cff808080Frostbolt (Rank 1)|r — Free")
end)
test("a level range lists each level", function()
    setup({})
    visit()
    local lines = ns.Plan.Levels(5, 20)
    eq(#lines, 3)
    eq(ns.Plan.Levels(11, 19)[1], "your trainer teaches nothing at that level.")
end)
test("icons are saved", function()
    setup({})
    _G.GetTrainerServiceInfo = function(i)
        local list = {}
        for _, s in ipairs(game.services) do if game.filters[s.kind] then list[#list + 1] = s end end
        local s = list[i]
        return s.name, s.kind, 1000 + i, s.level, s.rank
    end
    visit()
    eq(type(ns.data.MAGE.services["Blink|"].icon), "number")
end)
test("window rows: status per spell and the trainer's filters", function()
    setup({})
    visit()
    local all = { showAvailable = true, showUnavailable = true, showKnown = true }
    local rows = ns.Plan.Rows(10, all)
    eq(#rows, 6)
    local status = {}
    for _, r in ipairs(rows) do status[ns.Plan.Label(r.service)] = r.status end
    eq(status["Frostbolt (Rank 1)"], "used")
    eq(status["Frostbolt (Rank 2)"], "available")
    eq(status["Frost Nova (Rank 1)"], "available")
    eq(status["Blink"], "unavailable")
    eq(status["Fire Ward (Rank 1)"], "unavailable")
    eq(rows[1].service.level, 4, "trainer order")
    eq(#ns.Plan.Rows(10, { showAvailable = true }), 2)
    eq(#ns.Plan.Rows(10, { showKnown = true }), 1)
    eq(#ns.Plan.Rows(30, { showUnavailable = true }), 0)
end)
test("a rank is known once a higher rank is (the spellbook only keeps the highest)", function()
    -- Knows Frostbolt Rank 2 only: the game replaced Rank 1 in the spellbook.
    setup({ known = { [205] = true } })
    visit()
    local now = ns.Plan.TrainNow(ns.Plan.Services(), 10)
    eq(#now, 1); eq(now[1].name, "Frost Nova")
    for _, s in ipairs(ns.Plan.Services()) do
        if s.name == "Frostbolt" then eq(ns.Plan.IsKnown(s), true, s.rank) end
    end
end)
test("selected spells add up, known ones cost nothing", function()
    setup({})
    visit()
    local count, cost = ns.Plan.SelectedTotal({
        ["Frostbolt|Rank 2"] = true, ["Blink|"] = true, ["Frostbolt|Rank 1"] = true, ["Gone|"] = true,
    })
    eq(count, 3); eq(cost, 2200)
    eq(select(2, ns.Plan.SelectedTotal({})), 0)
end)
test("window rows without data", function()
    setup({})
    eq(ns.Plan.Rows(10, { showAvailable = true }), nil)
end)
test("level up announces what's new at that level", function()
    setup({})
    visit()
    fire("PLAYER_LEVEL_UP", 20)
    eq(ns.printed[2], "new at your trainer at level 20: Blink, Fire Ward (Rank 1) — 3800c")
    fire("PLAYER_LEVEL_UP", 21)
    eq(#ns.printed, 2, "nothing at 21")
    ns.settings.announce = false
    fire("PLAYER_LEVEL_UP", 24)
    eq(#ns.printed, 2, "announce off")
end)

-- UI smoke tests: run the window and panel code against permissive frame
-- stubs, to catch nil calls and typos. Layout is only checked in-game.
local named
local function stubFrame()
    local f = { shown = false, children = {} }
    return setmetatable(f, { __index = function(t, k)
        if k == "Text" or k == "Inset" or k == "Highlight" then
            local child = stubFrame(); rawset(t, k, child); return child
        end
        return function(self, ...)
            if k == "Show" then self.shown = true
            elseif k == "Hide" then self.shown = false
            elseif k == "SetShown" then self.shown = ... and true or false
            elseif k == "IsShown" then return self.shown
            elseif k == "GetChecked" then return true
            elseif k == "GetStringWidth" then return 50
            elseif k == "GetRect" then return 1000, 500, 270, 100 -- left, bottom, width, height
            elseif k == "GetWidth" then return 1920
            elseif k == "GetHeight" then return 1080
            elseif k == "SetText" then self.text = ...
            elseif k == "CreateTexture" or k == "CreateFontString" then return stubFrame()
            elseif k == "SetScript" then
                local name, fn = ...
                local scripts = rawget(self, "scripts") or {}
                rawset(self, "scripts", scripts)
                scripts[name] = fn
            end
        end
    end })
end
local function setupUI()
    setup({})
    ns.settings = { announce = true, showAvailable = true, showUnavailable = true, showKnown = false,
                    showPanel = true, panelShowNext = true, panelAnchor = "TOPRIGHT", panelPoint = "TOPRIGHT", panelRelPoint = "TOPRIGHT", panelX = -230, panelY = -260 }
    ns.DEFAULTS = { panelPoint = "TOPRIGHT", panelRelPoint = "TOPRIGHT", panelX = -230, panelY = -260 }
    named = {}
    _G.CreateFrame = function(_, name)
        local f = stubFrame()
        if name then named[name] = f end
        return f
    end
    _G.UIParent, _G.UISpecialFrames, _G.GameTooltip = stubFrame(), {}, stubFrame()
    _G.ButtonFrameTemplate_HidePortrait, _G.ButtonFrameTemplate_HideButtonBar = function() end, function() end
    _G.CreateScrollBoxListLinearView = function() return stubFrame() end
    _G.ScrollUtil = { InitScrollBoxListWithScrollBar = function() end }
    _G.ScrollBoxConstants = { RetainScrollPosition = true }
    _G.CreateDataProvider = function(t) return { rows = t } end
    _G.C_Texture = { GetAtlasInfo = function() return {} end }
    _G.NineSliceUtil = { ApplyLayout = function() end }
    _G.C_Spell.GetSpellTexture = function() return 1 end
    _G.GetMoney = function() return 400 end
    _G.EventRegistry = { RegisterCallback = function(_, ev, fn) handlers[ev] = { fn } end }
    _G.wipe = function(t) for k in pairs(t) do t[k] = nil end end
    _G.QUESTION_MARK_ICON = 0
    -- The shared window helpers, without replacing this test's own ns.On.
    local common = { settings = ns.settings }
    assert(loadfile("TrainerPlan/Common.lua"))("TrainerPlan", common)
    ns.NewWindow, ns.ScrollList = common.NewWindow, common.ScrollList
    assert(loadfile("TrainerPlan/Window.lua"))("TrainerPlan", ns)
    assert(loadfile("TrainerPlan/Panel.lua"))("TrainerPlan", ns)
end

test("window opens, filters and refreshes without errors", function()
    setupUI()
    visit()
    ns.Window:Toggle()
    local window = named.TrainerPlanFrame
    eq(window.shown, true)
    ns.Window:Refresh()
    eq(window.Footer.text, "Train now: 2 — 500c")
    ns.Window:Toggle()
    eq(window.shown, false)
end)
test("panel shows what you can train, hides when there's nothing", function()
    setupUI()
    fire("PLAYER_LOGIN")
    visit()
    ns.settings.panelShowNext = false
    ns.Panel:Refresh()
    local panel = named.TrainerPlanPanel
    local now, nxt = panel.sections.now, panel.sections.next
    eq(panel.shown, true)
    eq(now.total.text, "|cffff4040500c|r", "red: only 400c on hand")
    eq(nxt.title.shown, false, "next level off")
    eq(now.totalLabel.text, "Total", "one section: no subtotal")
    eq(panel.Total.shown, false)
    game.known = { [116] = true, [205] = true, [122] = true }
    ns.Panel:Refresh()
    eq(panel.shown, false, "nothing to train")
    -- Edit Mode shows it anyway, so it can be moved; dragging saves the position.
    fire("EditMode.Enter")
    eq(panel.shown, true)
    -- After a drag it's pinned at the top right again: 1270 - 1920, 600 - 1080.
    panel.scripts.OnDragStop(panel)
    eq(ns.settings.panelPoint, "TOPRIGHT"); eq(ns.settings.panelRelPoint, "TOPRIGHT")
    eq(ns.settings.panelX, -650); eq(ns.settings.panelY, -480)
    fire("EditMode.Exit")
    eq(panel.shown, false)
    ns.Panel:ResetPosition()
    eq(ns.settings.panelX, -230)
    ns.settings.showPanel = false
    game.known = {}
    ns.Panel:Refresh()
    eq(panel.shown, false, "turned off")
end)
test("panel shows the next level's spells (on by default)", function()
    setupUI()
    fire("PLAYER_LOGIN")
    visit()
    ns.Panel:Refresh()
    local panel = named.TrainerPlanPanel
    local now, nxt = panel.sections.now, panel.sections.next
    eq(now.title.text, "Train now")
    eq(nxt.title.text, "Next at level 20")
    eq(nxt.total.text, "|cffff40403800c|r")
    -- Both sections: each has a subtotal, and the combined total goes underneath.
    eq(now.totalLabel.text, "Subtotal"); eq(nxt.totalLabel.text, "Subtotal")
    eq(panel.Total.shown, true)
    eq(panel.Total.text, "|cffff40404300c|r", "500c + 3800c")
    -- Nothing to train now: the panel still shows what's next.
    game.known = { [116] = true, [205] = true, [122] = true }
    ns.Panel:Refresh()
    eq(panel.shown, true)
    eq(now.title.shown, false)
    eq(nxt.title.text, "Next at level 20")
    eq(nxt.totalLabel.text, "Total"); eq(panel.Total.shown, false)
    -- Past the last level: nothing now or next, so it hides.
    game.level = 30
    game.known = { [116] = true, [205] = true, [122] = true, [1953] = true, [8400] = true }
    ns.Panel:Refresh()
    eq(panel.shown, false, "nothing above level 30; Fire Ward has no spell ID so isn't in Train now")
end)
test("the panel is pinned at the chosen point without moving", function()
    setupUI()
    fire("PLAYER_LOGIN")
    visit()
    local s = ns.settings
    -- The stub panel sits at left 1000, bottom 500, 270 x 100 on a 1920 x 1080 screen.
    for _, case in ipairs({
        { "BOTTOMLEFT", 1000, 500 },
        { "CENTER", 1135 - 960, 550 - 540 },
        { "TOP", 1135 - 960, 600 - 1080 },
        { "RIGHT", 1270 - 1920, 550 - 540 },
    }) do
        s.panelAnchor = case[1]
        ns.Panel:Refresh()
        eq(s.panelPoint, case[1]); eq(s.panelRelPoint, case[1])
        eq(s.panelX, case[2], case[1] .. " x"); eq(s.panelY, case[3], case[1] .. " y")
    end
    eq(#ns.Panel.ANCHORS, 9)
    -- An older saved position (anchored elsewhere) is re-pinned the first time it's shown.
    s.panelAnchor, s.panelPoint, s.panelRelPoint = "TOPLEFT", "CENTER", "BOTTOMLEFT"
    ns.Panel:Refresh()
    eq(s.panelPoint, "TOPLEFT"); eq(s.panelX, 1000); eq(s.panelY, 600 - 1080)
end)
test("hovering a panel row shows that spell's tooltip", function()
    setupUI()
    -- CreateFrame order: panel, its Edit Mode highlight, then one hover area per row.
    local frames = {}
    local createFrame = _G.CreateFrame
    _G.CreateFrame = function(...) local f = createFrame(...); frames[#frames + 1] = f; return f end
    fire("PLAYER_LOGIN")
    visit()
    ns.Panel:Refresh()
    _G.CreateFrame = createFrame
    eq(#frames, 2 + 4, "two now + two next rows")
    local hover = frames[3]
    eq(hover.shown, true)
    hover.scripts.OnEnter(hover)
    eq(ns.tooltip.owner, hover)
    eq(type(ns.tooltip.service.name), "string")
end)
test("next level: the first level above yours with spells you don't know", function()
    setup({})
    visit()
    local level, list = ns.Plan.NextLevel(ns.Plan.Services(), 10)
    eq(level, 20); eq(#list, 2)
    level, list = ns.Plan.NextLevel(ns.Plan.Services(), 24)
    eq(level, nil); eq(list, nil)
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
