-- luajit tests/run.lua (from zone-info/): the generated zone data, and the map label.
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

-- Zone data -----------------------------------------------------------------------

local function zones()
    local ns = {}
    assert(loadfile("ZoneInfo/Zones.lua"))("ZoneInfo", ns)
    return ns.Zones
end

local function zone(z, id, f, min, max)
    local e = z[id]
    assert(e, "no entry for " .. id)
    eq(e.f, f, id .. " faction")
    eq(e.min, min, id .. " min")
    eq(e.max, max, id .. " max")
end

test("every zone map has an entry", function()
    local n = 0
    for _ in pairs(zones()) do n = n + 1 end
    eq(n, 51)
end)

test("factions and level ranges", function()
    local z = zones()
    zone(z, 1411, "H", 1, 14)   -- Durotar
    zone(z, 1429, "A", 1, 14)   -- Elwynn Forest
    zone(z, 1434, "C", 28, 50)  -- Stranglethorn Vale
    zone(z, 1425, "C", 38, 54)  -- The Hinterlands ("Hinterlands" in the Group Finder)
    zone(z, 2548, "C", 33, 54)  -- Riverglades
    zone(z, 2482, "C", 55, 60)  -- Mount Hyjal
    zone(z, 1454, "H", nil, nil) -- Orgrimmar
    zone(z, 1450, "C", nil, nil) -- Moonglade
    zone(z, 2521, "C", 1, 14)   -- Zephras Isle
    zone(z, 2665, "C", 1, 14)   -- Zephras Isle, the map without area data
end)

-- Map label -----------------------------------------------------------------------

local AREA_NAME, POI = 3, 4
local NAMES = { [1411] = "Durotar", [1454] = "Orgrimmar", [1429] = "Elwynn Forest" }
local ns, label, printed

-- The world map's area label, as Blizzard's AreaLabelFrameMixin draws it: the
-- highest-priority label's name, in the label colour.
local function newLabel()
    local l = { labelInfoByType = {} }
    l.Name = {
        SetText = function(self, t) self.text = t end,
        GetText = function(self) return self.text end,
        SetVertexColor = function(self, r, g, b) self.color = ("%g %g %g"):format(r, g, b) end,
    }
    function l:GetHighestPriorityLabelInfo()
        local best
        for t in pairs(self.labelInfoByType) do if not best or t > best then best = t end end
        return best and self.labelInfoByType[best]
    end
    function l:EvaluateLabels()
        local info = self:GetHighestPriorityLabelInfo()
        self.Name:SetText(info and info.name or "")
        self.Name:SetVertexColor(1, 0.9, 0.7)
    end
    return l
end

-- Shows one label of this type, as hovering does.
local function show(labelType, name)
    label.labelInfoByType = { [labelType] = { name = name } }
    label:EvaluateLabels()
    return label.Name.text
end

local function setup(providers)
    printed = {}
    _G.print = function(msg) printed[#printed + 1] = msg end
    _G.issecretvalue = function() return false end
    _G.hooksecurefunc = function(t, name, fn)
        local orig = t[name]
        t[name] = function(...) orig(...); fn(...) end
    end
    local onEvent
    _G.CreateFrame = function()
        return { RegisterEvent = function() end,
            SetScript = function(_, name, fn) if name == "OnEvent" then onEvent = fn end end }
    end
    _G.EventUtil = { ContinueOnAddOnLoaded = function(_, fn) fn() end }
    _G.MAP_AREA_LABEL_TYPE = { AREA_POI_BANNER = 2, AREA_NAME = AREA_NAME, POI = POI }
    _G.AREA_NAME_FONT_COLOR = { WrapTextInColorCode = function(_, t) return "<" .. t .. ">" end }
    _G.C_Map = { GetMapInfo = function(id) return NAMES[id] and { mapID = id, name = NAMES[id] } end }
    _G.AreaLabelDataProviderMixin = { OnSetAreaLabel = function() end }
    label = newLabel()
    local provider = { Label = label, OnSetAreaLabel = AreaLabelDataProviderMixin.OnSetAreaLabel }
    _G.WorldMapFrame = { dataProviders = providers or { [{}] = true, [provider] = true } }
    _G.ZoneInfoSettings = nil
    ns = {}
    for _, file in ipairs({ "Common", "Core", "Zones", "Label" }) do
        assert(loadfile("ZoneInfo/" .. file .. ".lua"))("ZoneInfo", ns)
    end
    onEvent(nil, "ADDON_LOADED", "ZoneInfo")
end

local HORDE = "|cffff2020Durotar|r"

test("text", function()
    setup()
    eq(ns.Label.Text(1411, "Durotar"), HORDE .. " <(1 - 14)>")
    eq(ns.Label.Text(1429, "Elwynn Forest"), "|cff3399ffElwynn Forest|r <(1 - 14)>")
    eq(ns.Label.Text(1454, "Orgrimmar"), "|cffff2020Orgrimmar|r", "no range")
    ns.settings.showLevels = false
    eq(ns.Label.Text(1411, "Durotar"), HORDE, "levels off")
    ns.settings.hordeColor = "ff00ff00"
    eq(ns.Label.Text(1454, "Orgrimmar"), "|cff00ff00Orgrimmar|r", "own colour")
end)

test("apply decorates a zone name", function()
    setup()
    eq(show(AREA_NAME, "Durotar"), HORDE .. " <(1 - 14)>")
    eq(label.Name.color, "1 1 1", "plain colour so the codes show")
end)

test("no double decoration", function()
    setup()
    show(AREA_NAME, "Durotar")
    ns.Label.Apply(label)
    eq(label.Name.text, HORDE .. " <(1 - 14)>")
end)

test("unknown names are left alone", function()
    setup()
    eq(show(AREA_NAME, "Kalimdor"), "Kalimdor")
end)

test("other label types are left alone", function()
    setup()
    eq(show(POI, "Durotar"), "Durotar")
end)

test("turned off shows the plain name", function()
    setup()
    show(AREA_NAME, "Durotar")
    ns.settings.enabled = false
    eq(show(AREA_NAME, "Durotar"), "Durotar")
end)

test("no provider", function()
    setup({ [{}] = true })
    eq(#printed, 1)
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
