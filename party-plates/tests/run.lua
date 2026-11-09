-- luajit tests/run.lua (from party-plates/): styling against stubbed nameplates.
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
local ns, handlers, timers, units, plates, colorHook, lastBorder

local function stubRegion()
    return setmetatable({ shown = false }, { __index = function(_, k)
        if k == "Show" then return function(self) self.shown = true end end
        if k == "Hide" then return function(self) self.shown = false end end
        if k == "GetFrameLevel" then return function() return 1 end end
        if k == "SetBackdropBorderColor" then
            return function(self, r, g, b) self.color = { r, g, b }; lastBorder = self end
        end
        return function() end
    end })
end

-- units: token -> { party, raid, class, me, secret }
local function plate(unit)
    local healthBar = { color = { 0.667, 0.667, 1 } }
    function healthBar:GetStatusBarColor() return unpack(self.color) end
    function healthBar:SetStatusBarColor(r, g, b) self.color = { r, g, b } end
    function healthBar:GetFrameLevel() return 1 end
    -- The plate (base) the game positions; the unit frame sits on it.
    local base = { strata = "BACKGROUND", w = 110, h = 45, scripts = {} }
    function base:GetFrameStrata() return self.strata end
    function base:GetFrameLevel() return 3 end
    function base:GetSize() return self.w, self.h end
    function base:HookScript(name, fn) self.scripts[name] = fn end
    local frame = { unit = unit, healthBar = healthBar, scale = 1, strata = "BACKGROUND", fill = true }
    function frame:IsForbidden() return false end
    function frame:SetScale(s) self.scale = s end
    function frame:GetScale() return self.scale end
    function frame:GetParent() return base end
    function frame:SetFrameStrata(s) self.strata = s end
    function frame:GetFrameStrata() return self.strata end
    function frame:GetFrameLevel() return 3 end
    function frame:ClearAllPoints() self.fill, self.point = false, nil end
    function frame:SetAllPoints() self.fill = true end
    function frame:SetPoint(p) self.point = p end
    function frame:SetSize(w, h) self.w, self.h = w, h end
    base.UnitFrame = frame
    return base
end

local function setup(settings)
    handlers, timers = {}, {}
    units = {
        nameplate1 = { party = true, class = "PRIEST" },
        nameplate2 = { party = false, class = "ROGUE" },
        nameplate3 = { party = false, raid = 4, class = "MAGE" },
        nameplate4 = { party = true, class = "WARRIOR", secret = true },
        nameplate5 = { me = true, party = true, class = "DRUID" },
    }
    plates = {}
    for token in pairs(units) do plates[token] = plate(token) end
    _G.print = function() end
    _G.issecretvalue = function(v) return v == SECRET end
    _G.CreateFrame = function() return stubRegion() end
    _G.hooksecurefunc = function(name, fn) assert(name == "CompactUnitFrame_UpdateHealthColor"); colorHook = fn end
    _G.C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
    _G.UnitIsUnit = function(u) return units[u].me == true end
    _G.UnitInParty = function(u) local x = units[u]; return x.secret and SECRET or x.party end
    _G.UnitInRaid = function(u) local x = units[u]; return x.secret and SECRET or x.raid end
    _G.UnitClass = function(u) return "x", units[u].class end
    _G.RAID_CLASS_COLORS = { PRIEST = { r = 1, g = 1, b = 1 }, ROGUE = { r = 1, g = 0.96, b = 0.41 },
        MAGE = { r = 0.25, g = 0.78, b = 0.92 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
    _G.C_NamePlate = {
        GetNamePlateForUnit = function(u) return plates[u] end,
        GetNamePlates = function() local l = {}; for _, p in pairs(plates) do l[#l + 1] = p end; return l end,
    }
    _G.PartyPlatesSettings = settings
    ns = {}
    local frame
    _G.CreateFrame = function()
        local f = stubRegion()
        rawset(f, "RegisterEvent", function() end)
        rawset(f, "SetScript", function(_, _, fn) frame = fn end)
        return f
    end
    assert(loadfile("PartyPlates/Common.lua"))("PartyPlates", ns)
    _G.CreateFrame = function() return stubRegion() end
    assert(loadfile("PartyPlates/Core.lua"))("PartyPlates", ns)
    assert(loadfile("PartyPlates/Plates.lua"))("PartyPlates", ns)
    ns.fire = function(event, ...) frame(nil, event, ...) end
    ns.fire("ADDON_LOADED", "PartyPlates")
end

local function frameOf(unit) return plates[unit].UnitFrame end

test("party and raid members are styled, others aren't", function()
    setup()
    for token in pairs(units) do ns.fire("NAME_PLATE_UNIT_ADDED", token) end
    eq(frameOf("nameplate1").scale, 1.2, "party")
    eq(frameOf("nameplate3").scale, 1.2, "raid")
    eq(frameOf("nameplate2").scale, 1, "stranger")
    eq(frameOf("nameplate5").scale, 1, "yourself")
    eq(frameOf("nameplate4").scale, 1, "secret identity: left alone")
    eq(frameOf("nameplate1").healthBar.color[2], 1, "priest white")
    eq(frameOf("nameplate3").healthBar.color[1], 0.25, "mage blue")
    eq(frameOf("nameplate2").healthBar.color[1], 0.667, "stranger keeps Blizzard's colour")
end)

test("a reused plate for a stranger is put back to normal", function()
    setup()
    ns.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    local f = frameOf("nameplate1")
    units.nameplate1.party = false -- same frame, now someone else / left the group
    ns.fire("GROUP_ROSTER_UPDATE")
    eq(f.scale, 1)
    eq(f.healthBar.color[1], 0.667, "Blizzard's colour restored")
end)

test("class colours are optional, and turning them off restores Blizzard's colour", function()
    setup({ classColors = false })
    ns.fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
    local f = frameOf("nameplate3")
    eq(f.scale, 1.2, "still bigger")
    eq(f.healthBar.color[1], 0.667, "no class colour")
    ns.settings.classColors = true
    ns.Plates.UpdateAll()
    eq(f.healthBar.color[1], 0.25)
    ns.settings.classColors = false
    ns.Plates.UpdateAll()
    eq(f.healthBar.color[1], 0.667)
end)

test("Blizzard recolouring the bar gets the class colour back", function()
    setup()
    ns.fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
    local f = frameOf("nameplate3")
    f.healthBar.color = { 0.5, 0.5, 0.5 } -- e.g. went offline
    colorHook(f)
    eq(f.healthBar.color[1], 0.25)
    ns.settings.classColors = false
    ns.Plates.UpdateAll()
    eq(f.healthBar.color[1], 0.5, "the latest Blizzard colour is restored")
end)

test("a plate whose unit frame isn't attached yet is styled next frame", function()
    setup()
    local f = frameOf("nameplate1")
    f.unit = nil -- Blizzard hasn't set it up yet
    ns.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    eq(f.scale, 1)
    f.unit = "nameplate1"
    timers[1]()
    eq(f.scale, 1.2)
end)

test("forbidden plates are never touched", function()
    setup()
    local f = frameOf("nameplate1")
    function f:IsForbidden() return true end
    ns.Plates.Update(f)
    eq(f.scale, 1)
end)

test("group members' plates draw one strata above the rest", function()
    setup()
    for token in pairs(units) do ns.fire("NAME_PLATE_UNIT_ADDED", token) end
    eq(frameOf("nameplate1").strata, "LOW", "party")
    eq(frameOf("nameplate3").strata, "LOW", "raid")
    eq(frameOf("nameplate2").strata, "BACKGROUND", "stranger")
    ns.settings.onTop = false
    ns.Plates.UpdateAll()
    eq(frameOf("nameplate1").strata, "BACKGROUND", "turned off")
    ns.settings.onTop = true
    ns.Plates.UpdateAll()
    units.nameplate1.party = false
    ns.Plates.UpdateAll()
    eq(frameOf("nameplate1").strata, "BACKGROUND", "a reused plate goes back down")
    eq(ns.Plates.Above("MEDIUM"), "HIGH")
    eq(ns.Plates.Above("TOOLTIP"), "TOOLTIP")
end)

test("colours parse from the swatch's AARRGGBB and from RRGGBB", function()
    setup()
    local r, g, b = ns.ParseColor("ffffd100")
    eq(r, 1); eq(math.floor(g * 100), 81); eq(b, 0)
    r = ns.ParseColor("#00ff66"); eq(r, 0)
    eq(ns.ParseColor("nothex"), nil); eq(ns.ParseColor("12345"), nil); eq(ns.ParseColor(nil), nil)
    ns.settings.borderColor = "garbage"
    eq(ns.BorderColor(), 1, "falls back to the default gold")
end)

test("the border uses the chosen colour, and a new colour applies straight away", function()
    setup({ borderColor = "ff00ff66" })
    ns.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    local border = lastBorder
    eq(border.shown, true)
    eq(border.color[1], 0); eq(border.color[2], 1)
    ns.settings.borderColor = "ffff0000"
    ns.Plates.UpdateAll()
    eq(border.color[1], 1); eq(border.color[2], 0)
    ns.settings.border = false
    ns.Plates.UpdateAll()
    eq(border.shown, false)
end)

test("/pp color sets the border colour from hex", function()
    setup()
    _G.SlashCmdList = {}
    assert(loadfile("PartyPlates/Commands.lua"))("PartyPlates", ns)
    SlashCmdList.PARTYPLATES("color #00FF66")
    eq(ns.settings.borderColor, "ff00ff66")
    SlashCmdList.PARTYPLATES("color nope")
    eq(ns.settings.borderColor, "ff00ff66", "bad input leaves it unchanged")
    SlashCmdList.PARTYPLATES("") -- status line formats without errors
end)

test("plates scale evenly from their bottom edge and follow the plate's size", function()
    setup()
    ns.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    local f, base = frameOf("nameplate1"), plates.nameplate1
    eq(f.fill, false, "no longer stretched over the plate")
    eq(f.point, "BOTTOM"); eq(f.w, 110); eq(f.h, 45); eq(f.scale, 1.2)
    base.w = 150
    base.scripts.OnSizeChanged(base)
    eq(f.w, 150, "follows the plate")
    units.nameplate1.party = false
    ns.Plates.UpdateAll()
    eq(f.fill, true, "a reused plate fills its plate again"); eq(f.scale, 1)
end)

test("party plates go above the highest strata any plate is in", function()
    setup()
    plates.nameplate2.strata = "MEDIUM" -- e.g. an enemy plate the game put higher
    plates.nameplate2.UnitFrame.strata = "MEDIUM"
    ns.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    eq(frameOf("nameplate1").strata, "HIGH")
    -- A plate appearing later in an even higher strata lifts the party plates again.
    plates.nameplate3.strata = "HIGH"
    plates.nameplate3.UnitFrame.strata = "HIGH"
    units.nameplate3.raid = nil
    ns.fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
    eq(frameOf("nameplate1").strata, "DIALOG")
    eq(#ns.Plates.Describe(), 5)
end)

test("size and settings are saved", function()
    setup({ scale = 1.4, junk = true })
    eq(ns.settings.junk, nil)
    eq(ns.settings.border, true)
    ns.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    eq(frameOf("nameplate1").scale, 1.4)
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
