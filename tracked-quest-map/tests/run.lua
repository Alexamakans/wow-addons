-- luajit tests/run.lua (from tracked-quest-map/): the map filter and the
-- zoomed-out markers against a stubbed world map.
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

local ns, game, menu, provider, pins, removeByTemplate

local ZONE, CONTINENT = 1, 2
local function newPin(id, x, y, template)
    return { id = id, x = x, y = y, shown = true, pinTemplate = template or "QuestPinTemplate",
        GetQuestID = function(self) return self.id end,
        SetShown = function(self, v) self.shown = v and true or false end,
        SetPosition = function(self, px, py) self.x, self.y = px, py end }
end

-- Quest 1 is watched, 2 isn't, 3 is super-tracked, 4 is focused in the quest log
-- (unless noFocus: while a quest is focused, only it gets zoomed-out markers).
-- On the zone map Blizzard pins quests 1 to 5. On the continent map it pins only
-- the super-tracked quest 3; zones 10 and 11 sit side by side on it.
local function setup(opts)
    opts = opts or {}
    game = { watched = { [1] = true }, superTracked = 3, focused = (not opts.noFocus) and 4 or nil, mapID = opts.mapID or ZONE,
        questPOI = true, noData = {}, pinTypes = {} }
    game.zoneQuests = {
        [10] = { { questID = 1, x = 0.5, y = 0.5 }, { questID = 2, x = 0, y = 1 },
                 { questID = 3, x = 0.2, y = 0.2 }, { questID = 6, x = 0.1, y = 0.1, isMapIndicatorQuest = true } },
        [11] = { { questID = 4, x = 1, y = 0 }, { questID = 5, x = 0.5, y = 0.5 } },
    }
    pins = {}
    function removeByTemplate(t)
        local kept = {}
        for _, p in ipairs(pins) do if p.pinTemplate ~= t then kept[#kept + 1] = p end end
        pins = kept
    end
    _G.QuestDataProviderMixin = {
        RemoveAllData = function() removeByTemplate("QuestPinTemplate") end,
        RefreshAllData = function(self)
            self:RemoveAllData()
            if game.mapID == ZONE then
                for id = 1, 5 do pins[#pins + 1] = newPin(id, 0.5, 0.5) end
            else
                pins[#pins + 1] = newPin(3, 0.9, 0.9)
            end
        end,
    }
    provider = { RemoveAllData = QuestDataProviderMixin.RemoveAllData,
        RefreshAllData = QuestDataProviderMixin.RefreshAllData,
        GetPinTemplate = function() return "QuestPinTemplate" end,
        AddQuest = function(self, id, x, y)
            local p = newPin(id, x, y, self:GetPinTemplate()); pins[#pins + 1] = p; return p
        end }
    -- Another provider whose methods error: the scan mustn't call them.
    local other = { GetPinTemplate = function() error("don't call me") end, RefreshAllData = function() end }
    menu = nil
    _G.WorldMapFrame = {
        dataProviders = (not opts.brokenMap) and { [provider] = true, [other] = true } or nil,
        WorldMapTrackingOptionsButton = (not opts.noMenu) and {} or nil,
        EnumeratePinsByTemplate = function(_, t)
            local list, i = {}, 0
            for _, p in ipairs(pins) do if p.pinTemplate == t then list[#list + 1] = p end end
            return function() i = i + 1; return list[i] end
        end,
        RemoveAllPinsByTemplate = function(_, t) removeByTemplate(t) end,
        SetPinTemplateType = function(_, t, kind) game.pinTypes[t] = kind end,
        RemovePin = function(_, pin)
            for i, p in ipairs(pins) do if p == pin then table.remove(pins, i) return end end
            error("removed a pin that isn't on the map")
        end,
        GetMapID = function() return game.mapID end,
        IsShown = function() return true end,
        DenormalizeHorizontalSize = function() return 1000 end,
        DenormalizeVerticalSize = function() return 700 end,
        GetCanvasContainer = function() return {} end,
    }
    _G.Enum = { UIMapType = { Continent = 2, Zone = 3 } }
    _G.MapUtil = { ShouldMapTypeShowQuests = function(t) return t ~= 2 end }
    _G.C_Map = {
        GetMapInfo = function(id) return { mapType = id == CONTINENT and 2 or 3 } end,
        GetMapChildrenInfo = function(id, mapType, all)
            assert(mapType == 3 and all == true)
            if id ~= CONTINENT then return {} end
            return { { mapID = 10 }, { mapID = 11 } }
        end,
        GetMapRectOnMap = function(zone)
            if zone == 10 then return 0, 0.5, 0, 0.5 end -- left, right, top, bottom
            return 0.5, 1, 0.5, 1
        end,
    }
    _G.GetCVarBool = function(cvar) assert(cvar == "questPOI"); return game.questPOI end
    -- Filling Blizzard's quest cache from the addon taints it (blocked pins in combat).
    _G.GetQuestsOnMapCached = function() error("addon must not fill GetQuestsOnMapCached's cache") end
    _G.HaveQuestData = function(id) return not game.noData[id] end
    _G.C_QuestLog = {
        GetQuestWatchType = function(id) return game.watched[id] and 0 or nil end,
        GetQuestsOnMap = function(id) return game.zoneQuests[id] end,
    }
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
    provider:RefreshAllData()
end

-- The shown pins as "id" or, with positions, "id@x,y".
local function shown(withPos)
    local list = {}
    for _, p in ipairs(pins) do
        if p.shown then
            list[#list + 1] = withPos and ("%d@%g,%g"):format(p.id, p.x, p.y) or tostring(p.id)
        end
    end
    table.sort(list)
    return table.concat(list, " ")
end

test("only tracked, super-tracked and focused quests show", function()
    setup()
    eq(shown(), "1 3 4")
end)

test("every map refresh filters again", function()
    setup()
    game.watched[2] = true
    provider:RefreshAllData()
    eq(shown(), "1 2 3 4")
    game.watched = {}; game.superTracked = nil; game.focused = nil
    provider:RefreshAllData()
    eq(shown(), "")
end)

test("the map's filter menu gets both toggles", function()
    setup()
    eq(menu.tag, "MENU_WORLD_MAP_TRACKING")
    local boxes = {}
    local root = {
        CreateDivider = function() end,
        CreateCheckbox = function(_, label, isSelected, toggle)
            local box = { label = label, isSelected = isSelected, toggle = toggle,
                SetOnEnter = function() end, SetOnLeave = function() end }
            boxes[label] = box
            return box
        end,
    }
    menu.fn(nil, root)
    eq(ns.Map.debug.menuCalls, 1); eq(ns.Map.debug.menuError, nil); eq(ns.Map.debug.hooked, 1)
    local box = boxes["Only tracked quests"]
    eq(box.isSelected(), true)
    box.toggle()
    eq(box.isSelected(), false)
    eq(shown(), "1 2 3 4 5", "filter off shows every pin")
    box.toggle()
    eq(shown(), "1 3 4")
    local zoomed = boxes["Quests on zoomed-out maps"]
    eq(zoomed.isSelected(), true)
    zoomed.toggle()
    eq(ns.settings.zoomedOut, false)
end)

test("an install error is reported instead of swallowed", function()
    setup({ brokenMap = true })
    eq(ns.Map.debug.installed, true)
    assert(ns.Map.debug.installError, "error kept for /qm debug")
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
    eq(shown(), "1 2 3 4 5")
end)

test("the setting is saved and restored", function()
    setup({ saved = { enabled = false, stale = 1 } })
    eq(ns.settings.stale, nil, "unknown keys pruned")
    eq(ns.settings.zoomedOut, true, "new setting gets its default")
    eq(shown(), "1 2 3 4 5")
    ns.Map.SetEnabled(true)
    eq(TrackedQuestMapSettings.enabled, true)
end)

test("zoomed out, every zone's quests are placed on the continent", function()
    setup({ mapID = CONTINENT, noFocus = true, saved = { enabled = false } })
    -- Quest 3 is Blizzard's own pin; 6 is a map indicator.
    eq(shown(true), "1@0.25,0.25 2@0,0.5 3@0.9,0.9 4@1,0.5 5@0.75,0.75")
    eq(ns.Map.debug.zones, 2); eq(ns.Map.debug.added, 4)
    -- Ours come from our own template (no restricted pass-through call), Blizzard's don't.
    local ours = 0
    for _, p in ipairs(pins) do
        if p.pinTemplate ~= "QuestPinTemplate" then
            ours = ours + 1
            eq(p.pinTemplate, "QuestPinTemplate, TrackedQuestMapPinTemplate")
        end
    end
    eq(ours, 4)
    eq(game.pinTypes["QuestPinTemplate, TrackedQuestMapPinTemplate"], "Button")
end)

test("zoomed out, only tracked quests get markers when the filter is on", function()
    setup({ mapID = CONTINENT, noFocus = true })
    eq(shown(), "1 3")
    eq(#pins, 2, "untracked quests get no pin at all")
    ns.Map.SetEnabled(false)
    eq(shown(), "1 2 3 4 5")
    ns.Map.SetEnabled(true)
    eq(shown(), "1 3"); eq(#pins, 2)
end)

test("zoomed out, the setting adds and removes the markers", function()
    setup({ mapID = CONTINENT, noFocus = true, saved = { enabled = false } })
    ns.Map.SetZoomedOut(false)
    eq(shown(), "3", "only Blizzard's own pin stays")
    ns.Map.SetZoomedOut(true)
    eq(shown(), "1 2 3 4 5")
    provider:RefreshAllData()
    eq(shown(), "1 2 3 4 5", "a refresh doesn't double them")
end)

test("zoomed out, the focused quest alone, and quests without data skipped", function()
    setup({ mapID = CONTINENT, noFocus = true, saved = { enabled = false } })
    game.noData[5] = true
    provider:RefreshAllData()
    eq(shown(), "1 2 3 4")
    game.focused = 2
    provider:RefreshAllData()
    eq(shown(), "2 3", "Blizzard's super-tracked pin is its own")
end)

test("zoomed out, nothing while quest markers are off", function()
    setup({ mapID = CONTINENT, noFocus = true, saved = { enabled = false } })
    game.questPOI = false
    provider:RefreshAllData()
    eq(shown(), "3")
end)

test("one quest in two overlapping zones gets one marker", function()
    setup({ mapID = CONTINENT, noFocus = true, saved = { enabled = false } })
    -- Both at 0.5,0.5 on the continent: zone 10's bottom right corner, zone 11's top left.
    game.zoneQuests[10][1] = { questID = 1, x = 1, y = 1 }
    game.zoneQuests[11] = { { questID = 1, x = 0, y = 0 } }
    provider:RefreshAllData()
    eq(shown(), "1 2 3")
end)

test("/way reads coordinates with and without a zone", function()
    setup()
    _G.SlashCmdList = _G.SlashCmdList or {}
    assert(loadfile("TrackedQuestMap/Way.lua"))("TrackedQuestMap", ns)
    local function parsed(msg)
        local zone, x, y = ns.Way.Parse(msg)
        return zone and ("%s|%g|%g"):format(zone, x, y) or "none"
    end
    eq(parsed("45.2 63.8"), "|45.2|63.8")
    eq(parsed("45.2,63.8"), "|45.2|63.8")
    eq(parsed("(45, 63)"), "|45|63")
    eq(parsed("45,2 63,8"), "|45.2|63.8")
    eq(parsed("Stranglethorn Vale 45.2, 63.8 the cave"), "Stranglethorn Vale|45.2|63.8")
    eq(parsed("#1436 45 63"), "#1436|45|63")
    eq(parsed("45"), "none")
    eq(parsed("450 63"), "none")
    eq(parsed("Westfall"), "none")
end)

test("/way finds zones by name, and pins the parent of a map that refuses pins", function()
    setup()
    assert(loadfile("TrackedQuestMap/Way.lua"))("TrackedQuestMap", ns)
    local maps = { [1] = { parentMapID = 0 }, [2] = { parentMapID = 1 }, [10] = { parentMapID = 2 } }
    C_Map.GetFallbackWorldMapID = function() return 2 end
    C_Map.GetMapInfo = function(id) return maps[id] end
    C_Map.GetMapChildrenInfo = function(id)
        eq(id, 1, "searches from the top map")
        return { { mapID = 10, name = "Stormwind City" }, { mapID = 11, name = "Un'Goro Crater" } }
    end
    eq(ns.Way.FindZone("stormwind"), 10)
    eq(ns.Way.FindZone("ungoro"), 11)
    eq(ns.Way.FindZone("#10"), 10)
    eq(ns.Way.FindZone("swc"), nil)

    local pin
    _G.CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function() return x, y end } end
    _G.UiMapPoint = { CreateFromCoordinates = function(m, x, y) return ("%d@%g,%g"):format(m, x, y) end }
    C_SuperTrack.SetSuperTrackedUserWaypoint = function() end
    C_Map.SetUserWaypoint = function(p) pin = p end
    C_Map.CanSetUserWaypointOnMap = function(id) return id == 2 end
    C_Map.GetWorldPosFromMapPos = function(_, p) return 0, CreateVector2D(p.x * 100, p.y * 100) end
    C_Map.GetMapPosFromWorldPos = function(_, w) return 2, CreateVector2D(w.x / 200, w.y / 200) end
    eq(ns.Way.Set(10, 50, 20), true)
    eq(pin, "2@0.25,0.1")
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
