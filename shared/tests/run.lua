-- luajit shared/tests/run.lua (from the repository root): Common.lua's helpers,
-- and every addon loaded from its .toc against a permissive stub client:
-- ADDON_LOADED, PLAYER_LOGIN, the options window and the slash commands must
-- run without errors.
local realPrint = print
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; realPrint("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(got, want, msg)
    if got ~= want then error((msg and msg .. ": " or "") .. "expected " .. tostring(want) .. ", got " .. tostring(got), 2) end
end

-- Anything the stubs don't define: callable, indexable, returns itself.
local magic
magic = setmetatable({}, {
    __index = function() return magic end,
    __newindex = function() end,
    __call = function() return magic end,
})

-- A fresh client: an environment for the addon's files, its events and settings UI.
-- saved: names of saved variables, nil until the addon creates them.
local function client(saved)
    local env, scripts, printed, settings = {}, {}, {}, { labels = {} }
    local errors = {} -- reported by event handlers (Common.lua runs each on its own)
    -- Frames get only the events they registered, as in the game. As in the game, a new
    -- frame is shown and Hide runs OnHide (so a window hidden while it's being built runs
    -- it before the rest exists). OnShow isn't run: windows refresh there, which means
    -- nothing on stub data.
    local function frame()
        local f = setmetatable({ events = {}, handlers = {}, shown = true }, { __index = function() return magic end })
        function f:SetScript(name, fn)
            if name == "OnEvent" then scripts[#scripts + 1] = { frame = self, fn = fn } end
            self.handlers[name] = fn
        end
        function f:SetShown(show)
            show = not not show
            if show == self.shown then return end
            self.shown = show
            local fn = not show and self.handlers.OnHide
            if fn then fn(self) end
        end
        function f:Show() self:SetShown(true) end
        function f:Hide() self:SetShown(false) end
        function f:IsShown() return self.shown end
        function f:HookScript() end
        function f:RegisterEvent(event) self.events[event] = true end
        function f:UnregisterEvent(event) self.events[event] = nil end
        function f:GetName() return "Stub" end
        function f:GetFrameLevel() return 1 end
        function f:GetText() return "" end
        return f
    end
    local stubs = {
        print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end,
        CreateFrame = frame,
        CreateSettingsButtonInitializer = function(name, text, click)
            settings.button = { name = name, text = text, click = click }
            settings.labels[#settings.labels + 1] = name
            return {}
        end,
        hooksecurefunc = function() end,
        geterrorhandler = function() return function(err) errors[#errors + 1] = err end end,
        issecretvalue = function() return false end,
        -- Values the addons compute with.
        UnitLevel = function() return 10 end,
        GetTime = function() return 0 end,
        GetMoney = function() return 0 end,
        GetMoneyString = function(copper) return tostring(copper) end,
        UnitGUID = function() return "Player-1-00000001" end,
        UnitName = function() return "Tester" end,
        GetRealmName = function() return "Realm" end,
        UnitFactionGroup = function() return "Alliance" end,
        time = os.time,
        InCombatLockdown = function() return false end,
        strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end,
        IsInRaid = function() return false end,
        GetNumGroupMembers = function() return 0 end,
        C_SkillInfo = { GetSkillLineInfoByID = function() return nil end },
        Minimap = { GetWidth = function() return 140 end, GetCenter = function() return 100, 100 end },
        GetCursorPosition = function() return 100, 100 end,
        C_Minimap = { GetNumTrackingTypes = function() return 0 end },
        SlashCmdList = {},
        UISpecialFrames = {}, -- a real list: inserting into the shared magic stub leaks into other addons
        C_Timer = { After = function() end, NewTicker = function() return magic end },
        Settings = {
            VarType = { Boolean = "boolean", Number = "number", String = "string" },
            RegisterVerticalLayoutCategory = function(name)
                settings.category = name
                return { GetID = function() return name end }, { AddInitializer = function()
                    settings.initializers = (settings.initializers or 0) + 1
                end }
            end,
            RegisterAddOnSetting = function(_, var, key, tbl, varType, label, default)
                settings.labels[#settings.labels + 1] = label
                settings[key] = { var = var, varType = varType, default = default, tbl = tbl }
                return { SetValueChangedCallback = function(_, fn) settings[key].onChange = fn end }
            end,
            CreateCheckbox = function() end, CreateSlider = function() end,
            CreateDropdown = function(_, _, options) settings.dropdownOptions = options; options() end, CreateColorSwatch = function() end,
            CreateSliderOptions = function() return { SetLabelFormatter = function() end } end,
            CreateControlTextContainer = function()
                local data = {}
                return { Add = function(_, v, l) data[#data + 1] = { v, l } end, GetData = function() return data end }
            end,
            RegisterAddOnCategory = function() settings.registered = true end,
            OpenToCategory = function(id) settings.opened = id end,
        },
    }
    stubs._G = env
    local isSaved = {}
    for _, name in ipairs(saved or {}) do isSaved[name] = true end
    setmetatable(env, { __index = function(_, k)
        if isSaved[k] then return nil end
        if stubs[k] ~= nil then return stubs[k] end
        if _G[k] ~= nil then return _G[k] end
        return magic
    end })
    local function fire(event, ...)
        for _, s in ipairs(scripts) do
            if s.frame.events[event] then s.fn(s.frame, event, ...) end
        end
        -- A handler's error fails the test, as it would show in the game.
        if #errors > 0 then
            local err = errors[1]
            errors = {}
            error(err, 0)
        end
    end
    return env, fire, printed, settings
end

local function savedVariables(dir, name)
    local names = {}
    for line in io.lines(dir .. "/" .. name .. ".toc") do
        local list = line:match("^## SavedVariables:%s*(.+)$") or line:match("^## SavedVariablesPerCharacter:%s*(.+)$")
        if list then
            for v in list:gmatch("[%w_]+") do names[#names + 1] = v end
        end
    end
    return names
end

local function loadAddon(dir, name, env, ns)
    for line in io.lines(dir .. "/" .. name .. ".toc") do
        if line:match("%.lua$") then
            local chunk = assert(loadfile(dir .. "/" .. line))
            setfenv(chunk, env)
            chunk(name, ns)
        end
    end
end

-- Common.lua on its own ----------------------------------------------------------

local function common(name, defaults)
    local env, fire, printed, settings = client({ name .. "Settings" })
    local ns = { DEFAULTS = defaults }
    local chunk = assert(loadfile("shared/Common.lua"))
    setfenv(chunk, env)
    chunk(name, ns)
    return ns, env, fire, printed, settings
end

test("common: RealmID parses player GUIDs", function()
    local ns = common("Demo", {})
    eq(ns.RealmID("Player-6951-01214A99"), 6951)
    eq(ns.RealmID("Creature-0-1"), nil)
    eq(ns.RealmID(nil), nil)
end)

test("common: Ago", function()
    local Ago = common("Demo", {}).Ago
    eq(Ago(30), "just now")
    eq(Ago(3600), "an hour ago")
    eq(Ago(86400), "yesterday")
    eq(Ago(2 * 86400), "2 days ago")
    eq(Ago(30, true), "now"); eq(Ago(300, true), "5m"); eq(Ago(2 * 86400, true), "2d")
end)

test("common: typed money reads as copper, and back", function()
    local ns = common("Demo", {})
    local P, T = ns.ParseMoney, ns.TypedMoney
    eq(P("1g 50s"), 15000); eq(P("75s"), 7500); eq(P("20c"), 20); eq(P("2g5s"), 20500)
    eq(P("75"), 7500); eq(P("0"), 0); eq(P(" 1G 2S 3C "), 10203)
    eq(P(""), nil); eq(P("abc"), nil); eq(P("5x"), nil)
    eq(T(15000), "1g 50s"); eq(T(20), "20c"); eq(T(0), "0c")
    for _, v in ipairs({ 0, 7, 150, 10203, 100000 }) do eq(P(T(v)), v) end
end)

test("common: ParseColor reads the swatch's AARRGGBB and RRGGBB", function()
    local ParseColor = common("Demo", {}).ParseColor
    local r, g, b = ParseColor("ffffd100")
    eq(r, 1); eq(math.floor(g * 100), 81); eq(b, 0)
    eq((ParseColor("#00ff66")), 0)
    eq(ParseColor("nothex"), nil); eq(ParseColor("12345"), nil); eq(ParseColor(nil), nil)
end)

test("common: PlateKit.Above steps one strata up; Fit then Restore returns to scale 1", function()
    local Kit = common("Demo", {}).PlateKit
    eq(Kit.Above("MEDIUM"), "HIGH")
    eq(Kit.Above("TOOLTIP"), "TOOLTIP")
    local parent = { GetSize = function() return 100, 10 end, HookScript = function() end, GetFrameStrata = function() return "LOW" end }
    local calls, scale, strata = {}, nil, nil
    local f = {
        GetParent = function() return parent end,
        ClearAllPoints = function() end, SetPoint = function() end, SetSize = function() end,
        SetScale = function(_, s) scale = s end,
        SetFrameStrata = function(_, s) strata = s end,
        SetAllPoints = function(_, p) calls[#calls + 1] = p end,
    }
    Kit.Fit(f, 1.5)
    eq(scale, 1.5)
    Kit.Restore(f)
    eq(scale, 1); eq(calls[1], parent); eq(strata, "LOW")
end)

-- Two addons (PartyPlates and KillOnSight) each raise their own frames; neither
-- may count the other's raised frame as the strata to beat, or they leapfrog.
test("common: PlateKit.Raise from two addons doesn't climb", function()
    local function plate()
        local p = { strata = "MEDIUM" }
        function p:GetFrameStrata() return self.strata end
        p.UnitFrame = { strata = "MEDIUM", GetParent = function() return p end }
        function p.UnitFrame:GetFrameStrata() return self.strata end
        function p.UnitFrame:SetFrameStrata(s) self.strata = s end
        function p.UnitFrame:SetScale() end
        function p.UnitFrame:ClearAllPoints() end
        function p.UnitFrame:SetAllPoints() end
        return p
    end
    local a, b = plate(), plate()
    local namePlates = { GetNamePlates = function() return { a, b } end }
    local nsA, envA = common("A", {}); envA.C_NamePlate = namePlates
    local nsB, envB = common("B", {}); envB.C_NamePlate = namePlates
    local function only(f) return function(x) return x == f end end
    for _ = 1, 5 do
        nsA.PlateKit.Raise(a.UnitFrame, only(a.UnitFrame))
        nsB.PlateKit.Raise(b.UnitFrame, only(b.UnitFrame))
    end
    eq(a.UnitFrame.strata, "HIGH"); eq(b.UnitFrame.strata, "HIGH")
    nsA.PlateKit.Restore(a.UnitFrame)
    eq(a.UnitFrame.strata, "MEDIUM")
    a.UnitFrame.strata = "DIALOG" -- unraised again: counts as any other plate
    nsB.PlateKit.Raise(b.UnitFrame, only(b.UnitFrame))
    eq(b.UnitFrame.strata, "FULLSCREEN")
end)

test("common: FuzzyScore tiers rank exact > prefix > word-start > substring > subsequence", function()
    local Score = common("Demo", {}).FuzzyScore
    local a, b = Score("linen cloth", "Linen Cloth"), Score("linen", "Linen Cloth")
    local c, d = Score("cloth", "Bolt of Cloth"), Score("olt", "Bolt of Cloth")
    local e = Score("lncl", "Linen Cloth")
    assert(a and b and c and d and e, "all match")
    assert(a > b and b > c and c > d and d > e, "tier order")
    eq(Score("htolc", "Linen Cloth"), nil)
    eq(Score("  ", "Linen Cloth"), nil)
end)

test("common: FullName joins with the separator, drops empty surname", function()
    Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
    local ns = common("Demo", {})
    eq(ns.FullName("Ana", "Smith"), "Ana Smith")
    eq(ns.FullName("Ana", nil), "Ana")
    eq(ns.FullName("Ana", ""), "Ana")
    Constants = nil
end)

-- On Forever every character has a first name and a surname, and the game wants both
-- wherever a character is named (whispers, mail, /invite).
local function names()
    local ns, env = common("Demo", {})
    env.Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
    local units = { player = { "Me", "Myself" }, party1 = { "Ana", "Smith" } }
    env.UnitNameUnmodified = function(unit)
        local n = units[unit]
        if n then return n[1], n[2] end
    end
    return ns, env
end

test("common: UnitFullName is first + surname", function()
    local ns, env = names()
    eq(ns.UnitFullName("party1"), "Ana Smith")
    eq(ns.PlayerFullName(), "Me Myself")
    eq(ns.UnitFullName("party2"), nil)
    env.issecretvalue = function(v) return v == "Ana" end
    eq(ns.UnitFullName("party1"), nil)
end)

test("common: MenuFullName reads a unit menu's name and surname", function()
    local ns, env = names()
    eq(ns.MenuFullName({ unit = "party1", name = "Ana" }), "Ana Smith")
    eq(ns.MenuFullName({ name = "Ana", surname = "Smith" }), "Ana Smith")
    eq(ns.MenuFullName({ name = "Ana Smith" }), "Ana Smith") -- a chat name, not split
    eq(ns.MenuFullName({ name = "" }), nil)
    eq(ns.MenuFullName(nil), nil)
    env.issecretvalue = function(v) return v == "Smith" end
    eq(ns.MenuFullName({ name = "Ana", surname = "Smith" }), nil)
end)

test("common: SameName compares full names, ignoring case", function()
    local ns = names()
    eq(ns.SameName("ana smith", "Ana Smith"), true)
    eq(ns.SameName("Ana", "Ana Smith"), false)
    eq(ns.SameName(nil, "Ana Smith"), false)
end)

test("common: SplitLeadingName takes the first two words as the name", function()
    local ns = names()
    local name, rest = ns.SplitLeadingName("Ana Smith  refreshing water ")
    eq(name, "Ana Smith"); eq(rest, "refreshing water")
    name, rest = ns.SplitLeadingName("Ana Smith")
    eq(name, "Ana Smith"); eq(rest, "")
    eq(ns.SplitLeadingName("Ana"), nil)
end)

test("common: Filter allows by mode, case-insensitively, keeping the listed spelling", function()
    local ns = common("FilterTest", {})
    local changes = 0
    local data = {}
    local f = ns.Filter.New(data, { onChange = function() changes = changes + 1 end,
        candidates = function() return { { name = "arcane intellect", note = "watched" }, { name = "Frost Armor" } } end })
    eq(data.mode, "block")
    eq(f:Allows("Frost Armor"), true, "block mode, empty: everything")
    f:SetAllowed("frost armor", false)
    eq(f:Allows("FROST ARMOR"), false)
    eq(f:Names()[1], "frost armor")
    f:SetAllowed("Frost Armor", false) -- already blocked: no change
    eq(changes, 1)
    local rows = f:Rows()
    eq(#rows, 2, "listed and candidate names merge")
    eq(rows[2].name, "frost armor"); eq(rows[2].allowed, false); eq(rows[2].listed, true)
    eq(rows[1].note, "watched")
    f:SetMode("allow")
    eq(f:Allows("Frost Armor"), true, "allow mode: the listed name")
    eq(f:Allows("Arcane Intellect"), false)
    f:SetAllowed("Frost Armor", false)
    eq(#f:Names(), 0)
    eq(ns.Filter.ParseName("  |cff71d5ff|Hspell:1459|h[Arcane Intellect]|h|r "), "Arcane Intellect")
    eq(ns.Filter.ParseName("   "), nil)
end)

test("events: a handler that errors doesn't stop the ones after it", function()
    local ns, env, fire = common("Demo", {})
    local reported, ran
    env.geterrorhandler = function() return function(err) reported = err end end
    ns.On("MAIL_CLOSED", function() error("boom") end)
    ns.On("MAIL_CLOSED", function() ran = true end)
    fire("MAIL_CLOSED")
    eq(ran, true); eq(tostring(reported):match("boom") ~= nil, true)
end)

-- ns.Requests: two embedded copies in one client share the registry.
local function requestsClient()
    local env = client({})
    local queued = {}
    env.C_Timer = { After = function(_, fn) queued[#queued + 1] = fn end }
    local function load(name)
        local ns = { DEFAULTS = {} }
        local chunk = assert(loadfile("shared/Common.lua"))
        setfenv(chunk, env)
        chunk(name, ns)
        return ns
    end
    local function runFrame()
        local q = queued
        queued = {}
        for _, fn in ipairs(q) do fn() end
    end
    return load("A"), load("B"), runFrame
end

test("common: Requests are shared between copies and merged in order", function()
    local a, b, runFrame = requestsClient()
    b.Requests.Register("Lists", 20, function()
        return { keep = { g1 = { [5] = { count = 2, reason = "for list X" } } },
            sends = { { from = "g2", to = "g1", toName = "Ann", itemID = 5, count = 3, reason = "for list X" } } }
    end)
    a.Requests.Register("Queue", 10, function()
        return { keep = { g1 = { [5] = { count = 1, reason = "queued for crafting" } } },
            sends = { { from = "g2", to = "g3", toName = "Bo", itemID = 7, count = 6, claim = 4, reason = "for crafting" } } }
    end)
    local keep = b.Requests.Keep("g1")
    eq(keep[5].count, 3); eq(keep[5].reason, "queued for crafting")
    local sends = a.Requests.Sends("g2")
    eq(#sends, 2); eq(sends[1].itemID, 7); eq(sends[2].toName, "Ann")
    eq(#a.Requests.Sends("g1"), 0)
    eq(a.Requests.Any(), true)
    -- What sources before "Lists" claimed: keeps on and sends from each character.
    local before = a.Requests.ClaimedBefore("Lists")
    eq(before.g1[5], 1); eq(before.g2[7], 4); eq(before.g2[5], nil)
    eq(next(a.Requests.ClaimedBefore("Queue")), nil)
    -- Re-registering replaces; listeners run once per frame with the changed names.
    local calls, seen = 0, nil
    b.Requests.OnChange(function(changed) calls = calls + 1; seen = changed end)
    runFrame(); calls = 0
    a.Requests.Register("Queue", 10, function() return {} end)
    a.Requests.Changed("Queue")
    runFrame()
    eq(calls, 1); eq(seen.Queue, true); eq(seen.Lists, nil)
    eq(b.Requests.Keep("g1")[5].count, 2)
    eq(#b.Requests.Sends("g2"), 1)
end)

test("common: Requests caches a source until it changes", function()
    local a, _, runFrame = requestsClient()
    local n = 0
    a.Requests.Register("S", 1, function() n = n + 1; return { keep = { g = { [1] = { count = n } } } } end)
    eq(a.Requests.Keep("g")[1].count, 1)
    eq(a.Requests.Keep("g")[1].count, 1)
    a.Requests.Changed("S")
    eq(a.Requests.Keep("g")[1].count, 2)
    runFrame()
end)

-- A client whose item names load on request: names[id] appears once fire()d.
local function itemClient()
    local ns, env, fire = common("Demo", {})
    local c = { names = {}, requests = {}, queued = {}, now = 0 }
    env.GetTime = function() return c.now end
    env.C_Timer = { After = function(_, fn) c.queued[#c.queued + 1] = fn end }
    env.C_Item = {
        GetItemNameByID = function(id) return c.loaded and c.loaded[id] end,
        GetItemInfoInstant = function(id) return c.names[id] ~= nil and id or nil end,
        RequestLoadItemDataByID = function(id) c.requests[#c.requests + 1] = id end,
    }
    c.loaded = {}
    function c.runFrame()
        local q = c.queued
        c.queued = {}
        for _, fn in ipairs(q) do fn() end
    end
    return ns, fire, c
end

test("item names: a missing name is asked once, and arriving names call back once per frame", function()
    local ns, fire, c = itemClient()
    c.names[1], c.names[2] = false, false -- known items, names not loaded
    local calls = {}
    local function redraw(ids) calls[#calls + 1] = #ids end
    eq(ns.ItemName(1, redraw), nil)
    eq(ns.ItemName(1, redraw), nil)
    eq(ns.ItemName(2, redraw), nil)
    eq(#c.requests, 2)
    c.loaded[1], c.loaded[2] = "Linen Cloth", "Wool Cloth"
    fire("ITEM_DATA_LOAD_RESULT", 1, true)
    fire("GET_ITEM_INFO_RECEIVED", 2, true)
    c.runFrame()
    eq(#calls, 1); eq(calls[1], 2)
    eq(ns.ItemName(1, redraw), "Linen Cloth")
end)

test("item names: an item the client can't name is never asked again; an unanswered one is, later", function()
    local ns, fire, c = itemClient()
    c.names[1], c.names[2] = false, false
    local called = false
    local function redraw() called = true end
    ns.ItemName(1, redraw)
    fire("ITEM_DATA_LOAD_RESULT", 1, false)
    c.runFrame()
    eq(called, false)
    c.now = 100
    eq(ns.ItemName(1, redraw), nil)
    eq(#c.requests, 1, "failed item asked again")
    eq(ns.ItemName(99, redraw), nil)
    eq(#c.requests, 1, "unknown ID asked for")
    ns.ItemName(2, redraw)          -- never answered
    c.now = 105; ns.ItemName(2, redraw)
    eq(#c.requests, 2)
    c.now = 111; ns.ItemName(2, redraw)
    eq(#c.requests, 3, "unanswered item not asked again after the retry delay")
end)

test("common: modifier gating, and one hint per tooltip and key", function()
    local ns, env = common("Demo", {})
    -- In the game a missing global is nil; the stub client returns a stand-in instead.
    env.ForeverTooltipHints = setmetatable({}, { __mode = "k" })
    local alt = false
    env.IsAltKeyDown = function() return alt end
    eq(ns.ModifierHeld("none"), true)
    eq(ns.ModifierHeld("alt"), false)
    alt = true
    eq(ns.ModifierHeld("alt"), true)
    local function tooltip()
        local t = { processingInfo = {}, lines = {} }
        function t:AddLine(text) self.lines[#self.lines + 1] = text end
        return t
    end
    local t = tooltip()
    ns.AddModifierHint(t, "alt")
    ns.AddModifierHint(t, "alt")
    eq(#t.lines, 1)
    eq(t.lines[1], "Hold Alt for details")
    ns.AddModifierHint(t, "shift")
    eq(#t.lines, 2, "a different key gets its own hint")
    ns.AddModifierHint(t, "none")
    eq(#t.lines, 2, "no hint without a key")
    t.processingInfo = {} -- rebuilt
    ns.AddModifierHint(t, "alt")
    eq(#t.lines, 3)
end)

test("common: the gating key redraws the shown hover and chat-link tooltips", function()
    local ns, env, fire = common("Demo", {})
    local function tooltip(shown)
        local t = { refreshed = 0 }
        function t:IsShown() return shown end
        function t:RefreshDataNextUpdate() self.refreshed = self.refreshed + 1 end
        return t
    end
    env.GameTooltip, env.ItemRefTooltip = tooltip(true), tooltip(true)
    ns.RefreshTooltipOnModifier(function() return "alt" end)
    fire("MODIFIER_STATE_CHANGED", "LALT", 1)
    eq(env.GameTooltip.refreshed, 1)
    eq(env.ItemRefTooltip.refreshed, 1, "a tooltip opened from a chat link")
    fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    eq(env.ItemRefTooltip.refreshed, 1, "another key")
    env.ItemRefTooltip = tooltip(false)
    fire("MODIFIER_STATE_CHANGED", "RALT", 0)
    eq(env.ItemRefTooltip.refreshed, 0, "hidden")
end)

test("bag slots: OnUpdate runs on Refresh and on the frame's UpdateItems", function()
    local ns, env = common("Demo", {})
    env.hooksecurefunc = function(t, name, fn) local o = t[name]; t[name] = function(...) o(...); fn(...) end end
    local button = { GetBagID = function() return 0 end, GetID = function() return 1 end }
    local frame = { UpdateItems = function() end, IsShown = function() return true end,
        EnumerateValidItems = function() return ipairs({ button }) end }
    -- Blizzard's enumerators cache a frame list on first call: an addon calling them first
    -- taints every bag open after (and the bank, which opens the bags).
    env.ContainerFrameUtil_EnumerateContainerFrames = function() error("taints the bags") end
    env.ContainerFrameUtil_GetShownFrameForID = function() error("taints the bags") end
    env.ContainerFrameContainer, env.ContainerFrameCombinedBags = { ContainerFrames = { frame } }, false
    env.BankPanel, env.BankPanelItemButtonMixin = false, false -- no bank here
    env.C_Container = { GetContainerItemID = function(bag, slot) return bag == 0 and slot == 1 and 2589 or nil end }
    local seen = 0
    ns.BagSlots.OnUpdate(function(b) eq(b, button); seen = seen + 1 end)
    ns.BagSlots.Refresh()
    eq(seen, 1, "refresh")
    frame:UpdateItems()
    eq(seen, 2, "UpdateItems")
    ns.BagSlots.Refresh()
    frame:UpdateItems()
    eq(seen, 4, "the frame is hooked once")
    local each = 0
    ns.BagSlots.Each(function() each = each + 1 end)
    eq(each, 1, "Each")
    eq(ns.BagSlots.ItemID(button), 2589)
    frame.MatchesBagID = function(_, id) return id == 0 end
    eq(ns.BagSlots.ShownFrameFor(0), frame, "shown frame for the backpack")
    eq(ns.BagSlots.ShownFrameFor(3), nil)
end)

test("bag slots: bank item buttons are included", function()
    local ns, env = common("Demo", {})
    env.hooksecurefunc = function(t, name, fn) local o = t[name]; t[name] = function(...) o(...); fn(...) end end
    env.ContainerFrameContainer, env.ContainerFrameCombinedBags = { ContainerFrames = {} }, false
    env.C_Container = { GetContainerItemID = function(bag, slot) return bag == 6 and slot == 3 and 4306 or nil end }
    env.BankPanelItemButtonMixin = { Refresh = function() end }
    local bankButton = { GetBankTabID = function() return 6 end, GetContainerSlotID = function() return 3 end }
    local active = { [bankButton] = true }
    env.BankPanel = { IsShown = function() return true end, EnumerateValidItems = function() return pairs(active) end }
    local seen = 0
    ns.BagSlots.OnUpdate(function(b) eq(b, bankButton); seen = seen + 1 end)
    ns.BagSlots.Refresh()
    eq(seen, 1, "refresh visits shown bank buttons")
    env.BankPanelItemButtonMixin.Refresh(bankButton)
    eq(seen, 2, "a bank button's own refresh")
    eq(ns.BagSlots.ItemID(bankButton), 4306)
    local each = 0
    ns.BagSlots.Each(function() each = each + 1 end)
    eq(each, 1, "Each includes bank buttons")
end)

test("common: TooltipItemLink ignores tooltips that are not whitelisted", function()
    local ns = common("Demo", {})
    eq(ns.TooltipItemLink({ IsForbidden = function() return false end }), nil)
end)

test("settings: defaults filled in, old settings dropped, then OnLoaded in order", function()
    local ns, env, fire = common("Demo", { a = true, b = 5 })
    env.DemoSettings = { b = 7, gone = 1 }
    local order = {}
    ns.OnLoaded(function() order[#order + 1] = "first:" .. tostring(ns.settings.b) end)
    ns.OnLoaded(function() order[#order + 1] = "second" end)
    fire("ADDON_LOADED", "Other")
    eq(#order, 0, "another addon loading")
    fire("ADDON_LOADED", "Demo")
    eq(table.concat(order, ","), "first:7,second")
    eq(ns.settings, env.DemoSettings)
    eq(ns.settings.a, true); eq(ns.settings.gone, nil)
end)

test("settings: MigrateSettings sees old keys before the merge", function()
    local ns, env, fire = common("Demo", { new = "d" })
    env.DemoSettings = { old = "x" }
    ns.MigrateSettings = function(saved) saved.new = saved.old end
    fire("ADDON_LOADED", "Demo")
    eq(ns.settings.new, "x")
    eq(ns.settings.old, nil)
end)

test("settings: MigrateSettings isn't called without saved settings", function()
    local ns, env, fire = common("Demo", { new = "d" })
    eq(env.DemoSettings, nil, "no saved settings")
    ns.MigrateSettings = function() error("called without saved settings") end
    fire("ADDON_LOADED", "Demo")
    eq(ns.settings.new, "d")
end)

test("chat: prefix in the addon's colour, debug only when on", function()
    local ns, _, fire, printed = common("Demo", { debug = false })
    ns.COLOR = "ff0000"
    ns.Print("hi")
    eq(printed[1], "|cffff0000Demo:|r hi")
    fire("ADDON_LOADED", "Demo")
    ns.Debug("hidden")
    eq(#printed, 1)
    ns.settings.debug = true
    ns.Debug("shown")
    eq(#printed, 2)
end)

test("options: setting types follow the defaults, callbacks fire", function()
    local ns, _, fire, _, settings = common("Demo", { on = true, size = 1.5, side = "LEFT" })
    local changed = 0
    ns.OnLoaded(function()
        local o = ns.Options
        o:Begin()
        o:Checkbox("on", "On", "tip", function() changed = changed + 1 end)
        o:Slider("size", "Size", "tip", 1, 3, 0.1, tostring)
        o:Dropdown("side", "Side", { { "LEFT", "Left" } }, "tip")
        o:End()
    end)
    fire("ADDON_LOADED", "Demo")
    eq(settings.category, "Demo"); eq(settings.registered, true)
    eq(settings.on.var, "DEMO_ON"); eq(settings.on.varType, "boolean")
    eq(settings.size.varType, "number"); eq(settings.side.varType, "string")
    eq(settings.on.tbl, ns.settings, "reads and writes the saved settings")
    settings.on.onChange()
    eq(changed, 1)
    ns.Options:Open()
    eq(settings.opened, "Demo")
end)

test("edit mode snap: nearest edge or centre within range, per axis", function()
    local ns = common("Demo", {})
    local Snap = ns.EditMode.Snap
    local rect = { left = 100, bottom = 200, width = 50, height = 20 } -- x 100/125/150, y 200/210/220
    local dx, dy = Snap(rect, { x = { 153, 96 }, y = { 300 } }, 8)
    eq(dx, 3, "right edge to 153 beats left edge to 96")
    eq(dy, 0, "nothing within range")
    dx, dy = Snap(rect, { x = { 127, 152 }, y = { 213 } }, 8)
    eq(dx, 2, "centre to 127 is closer than right edge to 152")
    eq(dy, 3, "centre to 213")
    dx, dy = Snap(rect, { x = { 109 }, y = {} }, 8)
    eq(dx, 0, "9 away is out of range")
end)

test("tag setting: resolves through ItemTagsAPI, falls back by name", function()
    local ns, env = common("Demo", {})
    local TS = ns.TagSetting
    eq(TS.Available(), false); eq(TS.Resolve(0, "DE"), nil, "no ItemTags")
    local tags = { { id = 1, name = "Vendor" }, { id = 5, name = "de" } }
    env.ItemTagsAPI = {
        Tags = function() return tags end,
        FindTag = function(name)
            for _, t in ipairs(tags) do if t.name:lower() == name:lower() then return t end end
        end,
        ItemTag = function(id) return id == 42 and tags[1] or nil end,
    }
    eq(TS.Available(), true)
    eq(TS.Resolve(TS.AUTO, "DE"), 5, "automatic: the tag named DE")
    eq(TS.Resolve(1, "DE"), 1, "chosen")
    eq(TS.Resolve(9, "DE"), 5, "deleted choice falls back")
    eq(TS.Resolve(TS.NONE, "DE"), nil, "none")
    eq(TS.ItemTagID(42), 1); eq(TS.ItemTagID(43), nil)
    local c = TS.Choices("Vendor")
    eq(#c, 4); eq(c[1][1], 0); eq(c[1][2], 'Automatic (a tag named "Vendor")')
    eq(c[2][1], 1); eq(c[2][2], "Vendor"); eq(c[4][1], -1); eq(c[4][2], "None")
end)

local function priceAH(t) return function(f) return t[f] end end

test("price: PickSell", function()
    local P = common("Demo", {}).Price
    local ah = priceAH({ curMed = 100, weekLow = 80 })
    local a, b = P.PickSell("curMed", false, false, nil, ah); eq(a, 100); eq(b, "ah")
    eq((P.PickSell("curMed", false, true, nil, ah)), 95)
    eq((P.PickSell("weekMed", false, false, nil, ah)), 100, "7d falls back to now")
    eq((P.PickSell("weekLow", false, false, nil, ah)), 80)
    a, b = P.PickSell("curHigh", false, true, 30, ah); eq(a, 30); eq(b, "vendor")
    a, b = P.PickSell("curMed", true, true, 96, ah); eq(a, 96); eq(b, "vendor")
    a, b = P.PickSell("curMed", true, true, 95, ah); eq(a, 95); eq(b, "ah", "a tie stays AH")
    a, b = P.PickSell("vendor", true, true, 30, ah); eq(a, 30); eq(b, "vendor")
    a, b = P.PickSell("curMed", true, true, 0, ah); eq(a, 95); eq(b, "ah")
    eq(P.PickSell("curHigh", true, true, nil, ah), nil)
    a, b = P.PickSell("curMed", true, true, 50, nil); eq(a, 50); eq(b, "vendor")
    eq(P.PickSell("vendor", true, true, 0, ah), nil)
end)

test("price: PickBuy", function()
    local P = common("Demo", {}).Price
    local ah = priceAH({ curMed = 100, weekLow = 80 })
    eq(P.PickBuy("curMed", nil, ah), 100)
    eq(P.PickBuy("curMed", 60, ah), 60)
    eq(P.PickBuy("weekMed", nil, ah), 100)
    eq(P.PickBuy("curHigh", 60, ah), 60)
    eq(P.PickBuy("curHigh", nil, ah), nil)
end)

test("price: ListingUnit", function()
    local P = common("Demo", {}).Price
    local function near(got, want) if math.abs(got - want) > 1e-9 then error("expected " .. want .. ", got " .. tostring(got), 2) end end
    near(P.ListingUnit(10, 150, 40, 30, nil), 15)
    near(P.ListingUnit(10, 40, 4, 30, nil), (40 + 6 * 30) / 10)
    near(P.ListingUnit(10, 40, 4, nil, nil), 10)
    near(P.ListingUnit(10, 150, 40, 30, 12), 12)
    near(P.ListingUnit(5, nil, nil, 30, nil), 30)
    eq(P.ListingUnit(5, nil, nil, nil, nil), nil)
end)

test("price: Sell and Buy read AuctionValueAPI", function()
    local ns, env = common("Demo", {})
    local P = ns.Price
    env.AuctionValueAPI = {
        Price = function(_, f) return ({ curMed = 100, curHigh = 40 })[f] end,
        VendorBuy = function() return 55 end,
        CostFor = function(_, n) return 120, 4 end,
    }
    local settings = { sellSource = "curMed", vendorWhenHigher = true, ahCut = true }
    eq((P.Sell(5, settings, 10)), 95)
    eq(P.Buy(5, "listings", 3), P.ListingUnit(3, 120, 4, 40, 55))
    env.AuctionValueAPI = nil
    local v, w = P.Sell(5, settings, 10); eq(v, 10); eq(w, "vendor")
    eq(P.Buy(5, "curMed"), nil)
end)

test("price: Valid", function()
    local P = common("Demo", {}).Price
    eq(P.Valid(P.SELL_SOURCES, "curMed"), true)
    eq(P.Valid(P.SELL_SOURCES, "listings"), false)
    eq(P.Valid(P.BUY_SOURCES, "listings"), true)
    eq(P.Valid(P.BUY_SOURCES, nil), false)
end)

test("price: options add the shared controls", function()
    local ns, _, fire, _, settings = common("Demo",
        { sellSource = "curMed", vendorWhenHigher = true, ahCut = true, buySource = "curHigh" })
    ns.OnLoaded(function()
        ns.Options:Begin()
        ns.Price.SellOptions(ns.Options)
        ns.Price.BuyOptions(ns.Options)
        ns.Options:End()
    end)
    fire("ADDON_LOADED", "Demo")
    eq(settings.sellSource.varType, "string")
    eq(settings.vendorWhenHigher.varType, "boolean")
    eq(settings.ahCut.varType, "boolean")
    eq(settings.buySource.varType, "string")
end)

test("options: dropdown choices can be a function, read each time the list opens", function()
    local ns, _, fire, _, settings = common("Demo", { who = "" })
    local names = { { "", "(none)" } }
    ns.OnLoaded(function()
        ns.Options:Begin()
        ns.Options:Dropdown("who", "Who", function() return names end, "tip")
        ns.Options:End()
    end)
    fire("ADDON_LOADED", "Demo")
    eq(#settings.dropdownOptions(), 1)
    names[2] = { "Bob", "Bob" }
    eq(#settings.dropdownOptions(), 2)
end)

test("options: buttons are added to the layout and call back", function()
    local ns, _, fire, _, settings = common("Demo", {})
    local clicked = 0
    ns.OnLoaded(function()
        ns.Options:Begin()
        ns.Options:Button("Forget", "Forget...", function() clicked = clicked + 1 end, "tip")
        ns.Options:End()
    end)
    fire("ADDON_LOADED", "Demo")
    eq(settings.button.name, "Forget"); eq(settings.button.text, "Forget...")
    eq(settings.initializers, 1)
    settings.button.click()
    eq(clicked, 1)
end)

-- Every addon --------------------------------------------------------------------

local ADDONS = {}
for toc in io.popen("ls */*/*.toc"):lines() do
    local dir, name = toc:match("^(.+)/([^/]+)%.toc$")
    ADDONS[#ADDONS + 1] = { dir = dir, name = name }
end

test("every addon embeds the current Common.lua", function()
    local want = io.open("shared/Common.lua"):read("*a")
    for _, a in ipairs(ADDONS) do
        local f = io.open(a.dir .. "/Common.lua")
        eq(f and f:read("*a") == want, true, a.dir .. "/Common.lua (run scripts/sync-shared.sh)")
    end
end)

test("no two addons use the same slash command", function()
    local owner = {}
    for _, a in ipairs(ADDONS) do
        for file in io.popen("ls " .. a.dir .. "/*.lua"):lines() do
            for cmd in io.open(file):read("*a"):gmatch('SLASH_[%w_]-%d+%s*=%s*"([^"]+)"') do
                cmd = cmd:lower()
                if owner[cmd] and owner[cmd] ~= a.name then
                    error(cmd .. " is used by " .. owner[cmd] .. " and " .. a.name)
                end
                owner[cmd] = a.name
            end
        end
    end
end)

for _, a in ipairs(ADDONS) do
    test(a.name .. ": loads, builds its options and runs its commands", function()
        local env, fire, _, settings = client(savedVariables(a.dir, a.name))
        local ns = {}
        loadAddon(a.dir, a.name, env, ns)
        fire("ADDON_LOADED", a.name)
        fire("PLAYER_LOGIN")
        eq(type(env[a.name .. "Settings"]), "table", "saved settings")
        eq(settings.registered, true, "options window registered")
        for _, label in ipairs(settings.labels) do
            if #label > 26 then error(a.name .. ": label too long (" .. #label .. "): " .. label) end
        end
        for key, s in pairs(settings) do
            if type(s) == "table" and s.var then
                eq(ns.DEFAULTS[key] ~= nil, true, "option " .. key .. " has a default")
                eq(s.varType, type(ns.DEFAULTS[key]), "option " .. key .. " type")
            end
        end
        for _, fn in pairs(env.SlashCmdList) do
            fn("")
            fn("no-such-command")
        end
    end)
end

-- A local used above its declaration reads a global instead, nil in the game; the stub
-- client hides that by answering every unknown global. Lowercase globals that aren't Lua's
-- or the game's are that mistake.
local KNOWN_LOWERCASE = {}
for name in ([[assert error geterrorhandler getmetatable hooksecurefunc ipairs issecretvalue
    math next pairs pcall print rawget rawset select setmetatable string strtrim table time
    tonumber tostring type unpack wipe xpcall bit coroutine date debugstack format gsub
    securecall securecallfunction strsplit strjoin tinsert tremove sort floor max min]]):gmatch("%S+") do
    KNOWN_LOWERCASE[name] = true
end
test("addon code reads no undeclared lowercase globals", function()
    local files = io.popen("ls */*/*.lua")
    local bad = {}
    for file in files:lines() do
        if file:find("/tests/", 1, true) then goto continue end
        local listing = io.popen("luajit -bl '" .. file .. "'")
        for name in listing:read("*a"):gmatch('GGET[^\n]-"([a-z][%w_]*)"') do
            if not KNOWN_LOWERCASE[name] then bad[#bad + 1] = file .. ": " .. name end
        end
        listing:close()
        ::continue::
    end
    files:close()
    eq(table.concat(bad, ", "), "")
end)

-- Windows come from ns.NewWindow, which brings them to the front when opened or clicked
-- so they never show through each other. Only panels docked to a Blizzard frame build
-- their own.
local DOCKED_PANELS = {
    ["auction-value/AuctionValue/AHPanel.lua"] = true, -- on the auction house
    ["mail-stash/MailStash/Panel.lua"] = true, -- on the mailbox
}
test("addon windows are made with ns.NewWindow", function()
    local bad = {}
    local files = io.popen("ls */*/*.lua")
    for file in files:lines() do
        if not (file:find("/tests/", 1, true) or file:find("/Common.lua", 1, true) or DOCKED_PANELS[file]) then
            if io.open(file):read("*a"):find('"ButtonFrameTemplate"', 1, true) then bad[#bad + 1] = file end
        end
    end
    files:close()
    eq(table.concat(bad, ", "), "")
end)

-- Glyphs the game's default font doesn't have show as boxes (docs/forever-notes.md).
-- Comments may use them; code may not.
local MISSING_GLYPHS = { "→" }
test("addon code shows no glyphs the game font lacks", function()
    local bad = {}
    local files = io.popen("ls */*/*.lua")
    for file in files:lines() do
        if file:find("/tests/", 1, true) then goto continue end
        local n = 0
        for line in io.lines(file) do
            n = n + 1
            local comment = line:find("--", 1, true) or #line + 1
            for _, glyph in ipairs(MISSING_GLYPHS) do
                local at = line:find(glyph, 1, true)
                if at and at < comment then bad[#bad + 1] = file .. ":" .. n .. " " .. glyph end
            end
        end
        ::continue::
    end
    files:close()
    eq(table.concat(bad, ", "), "")
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
