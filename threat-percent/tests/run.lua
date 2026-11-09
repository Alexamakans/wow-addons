-- luajit tests/run.lua (from threat-percent/): threat text on stubbed nameplates,
-- with plain and hidden (secret) threat values.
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

-- Secret values: any comparison or arithmetic on them is an error, as in the game.
local secretMT = {
    __eq = function() error("compared a secret value") end,
    __lt = function() error("compared a secret value") end,
    __le = function() error("compared a secret value") end,
    __add = function() error("arithmetic on a secret value") end,
    __tostring = function() return "<secret>" end,
}
local function secret(v) return setmetatable({ v = v }, secretMT) end
local function isSecret(v) return getmetatable(v) == secretMT end
local function reveal(v) if isSecret(v) then return v.v end return v end

local COLORS = { [0] = { 0.69, 0.69, 0.69 }, { 1, 1, 0.47 }, { 1, 0.6, 0 }, { 1, 0, 0 } }

local ns, handlers, threat, situation, plates, inGroup, tank

local function widget()
    local w = { shown = false }
    function w:ClearAllPoints() end
    function w:SetPoint(p) self.point = self.point or p end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    return w
end

-- The badge's font string: the game formats secret values itself; the test
-- reveals them to check, and a hidden number measures as a secret width.
local function fontString()
    local t = widget()
    function t:GetFont() return "Fonts\\FRIZQT__.TTF", 12, "" end
    function t:SetFont(_, size, flags) self.size, self.flags = size, flags end
    function t:SetShadowOffset() end
    function t:SetFormattedText(fmt, v) self.value = fmt:format(reveal(v)); self.secret = isSecret(v) end
    function t:GetUnboundedStringWidth()
        if self.secret then return secret(7 * #self.value) end
        return 7 * #self.value
    end
    function t:SetTextColor(r, g, b) self.color = { reveal(r), reveal(g), reveal(b) } end
    return t
end

local function badgeFrame(parent)
    local b = widget()
    function b:SetPoint(p) self.point = p end
    function b:SetSize(w, h) self.width, self.height = w, h end
    function b:SetWidth(w)
        if isSecret(w) then error("secret width") end
        self.width = w
    end
    function b:CreateTexture()
        local tex = widget()
        function tex:SetColorTexture() end
        function tex:SetVertexColor(r, g, b, a) self.color = { reveal(r), reveal(g), reveal(b), a } end
        return tex
    end
    function b:CreateFontString() return fontString() end
    parent.badge = b
    return b
end

local function plate(unit)
    local frame = { unit = unit, healthBar = {} }
    function frame:IsForbidden() return false end
    return { UnitFrame = frame }
end

local function setup(settings)
    handlers = {}
    inGroup, tank = true, false
    -- unit -> { isTanking, status, raw, lead } or nil (not on its threat list)
    threat = {}
    situation = {} -- unit -> threat status from UnitThreatSituation
    plates = { nameplate1 = plate("nameplate1"), nameplate2 = plate("nameplate2") }
    _G.print = function() end
    _G.issecretvalue = isSecret
    _G.UnitDetailedThreatSituation = function(_, unit)
        local t = threat[unit]
        if not t then return end
        return t[1], t[2], 0, t[3]
    end
    -- The plain status, hidden separately from the numbers.
    _G.UnitThreatSituation = function(_, unit) return situation[unit] end
    _G.UnitThreatPercentageOfLead = function(_, unit) return threat[unit] and threat[unit][4] end
    _G.UnitClassification = function() return "normal" end
    _G.IsInGroup = function() return inGroup end
    _G.PlayerUtil = { IsPlayerEffectivelyTank = function() return tank end }
    _G.GetThreatStatusColor = function(s)
        if isSecret(s) then error("GetThreatStatusColor: secret status from an addon") end
        local c = COLORS[s]; return c[1], c[2], c[3]
    end
    _G.CreateColor = function(r, g, b) return { r = r, g = g, b = b, GetRGB = function(c) return c.r, c.g, c.b end } end
    _G.Enum = { LuaCurveType = { Step = 1 } }
    -- Only the boolean colour picker takes hidden values from addon code.
    _G.C_CurveUtil = {
        EvaluateColorFromBoolean = function(b, yes, no)
            local c = reveal(b) and yes or no
            return CreateColor(secret(c.r), secret(c.g), secret(c.b))
        end,
    }
    _G.C_NamePlate = {
        GetNamePlateForUnit = function(u) return plates[u] end,
        GetNamePlates = function() local l = {}; for _, p in pairs(plates) do l[#l + 1] = p end; return l end,
    }
    _G.C_Timer = { After = function(_, fn) fn() end }
    _G.ThreatPercentSettings = settings
    local onEvent
    _G.CreateFrame = function(_, _, parent)
        if parent then return badgeFrame(parent) end
        return { RegisterEvent = function() end, SetScript = function(_, _, fn) onEvent = fn end }
    end
    ns = {}
    for _, file in ipairs({ "Common", "Core", "Threat" }) do
        assert(loadfile("ThreatPercent/" .. file .. ".lua"))("ThreatPercent", ns)
    end
    ns.fire = function(event, ...) onEvent(nil, event, ...) end
    ns.fire("ADDON_LOADED", "ThreatPercent")
end

local function badge(unit) return plates[unit].UnitFrame.badge end

test("shows your threat against whoever has aggro, in the threat colour", function()
    setup()
    threat.nameplate1 = { false, 1, 87.4 } -- not tanking, yellow
    ns.fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    eq(badge("nameplate1").text.value, "87%"); eq(badge("nameplate1").shown, true)
    eq(badge("nameplate1").text.color[3], 0.47, "yellow")
    eq(badge("nameplate2"), nil, "not on its threat list: nothing")
end)

test("while tanking it shows your lead over second place", function()
    setup()
    threat.nameplate1 = { true, 3, 100, 152.6 }
    ns.fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    eq(badge("nameplate1").text.value, "153%")
    eq(badge("nameplate1").text.color[2], 0, "red: securely tanking")
end)

test("a tank who has lost aggro is orange", function()
    setup()
    tank = true
    threat.nameplate1 = { false, 1, 95 }
    ns.fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    eq(badge("nameplate1").text.color[2], 0.6)
end)

test("0% and dropping off the threat list hide it", function()
    setup()
    threat.nameplate1 = { false, 0, 40 }
    ns.fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    eq(badge("nameplate1").shown, true)
    threat.nameplate1 = { false, 0, 0 }
    ns.fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    eq(badge("nameplate1").shown, false)
    threat.nameplate1 = { false, 0, 40 }
    ns.fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    threat.nameplate1 = nil
    ns.fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    eq(badge("nameplate1").shown, false)
end)

test("hidden numbers with a readable status: normal threat colours", function()
    setup()
    threat.nameplate1 = { secret(false), secret(2), secret(64.6) }
    situation.nameplate1 = 2
    ns.fire("UNIT_THREAT_LIST_UPDATE", "nameplate1") -- errors if anything compares them
    eq(badge("nameplate1").text.value, "65%")
    eq(badge("nameplate1").text.color[2], 0.6, "orange")
    eq(badge("nameplate1").border.color[2], 0.6)
    tank = true
    situation.nameplate1 = 1
    ns.Threat.UpdateAll()
    eq(badge("nameplate1").text.color[2], 0.6, "tank not tanking: orange")
    situation.nameplate1 = 3
    ns.Threat.UpdateAll()
    eq(badge("nameplate1").text.color[2], 0, "tank tanking: red")
end)

test("status hidden too: the game picks red or grey/orange from the tanking flag", function()
    setup()
    threat.nameplate1 = { secret(true), secret(3), secret(100) }
    situation.nameplate1 = secret(3)
    ns.fire("UNIT_THREAT_LIST_UPDATE", "nameplate1") -- errors on any secret misuse
    eq(badge("nameplate1").text.value, "100%")
    eq(badge("nameplate1").text.color[2], 0, "tanking: red")
    eq(badge("nameplate1").border.color[2], 0)
    threat.nameplate1 = { secret(false), secret(1), secret(40) }
    ns.Threat.UpdateAll()
    eq(badge("nameplate1").text.color[1], 0.69, "not tanking: grey")
    tank = true
    ns.Threat.UpdateAll()
    eq(badge("nameplate1").text.color[2], 0.6, "a tank not tanking: orange")
end)

test("only in a group by default, and the options apply", function()
    setup()
    threat.nameplate1 = { false, 1, 87 }
    inGroup = false
    ns.Threat.UpdateAll()
    eq(badge("nameplate1"), nil, "solo: hidden")
    ns.settings.onlyInGroup = false
    ns.Threat.UpdateAll()
    eq(badge("nameplate1").shown, true)
    eq(badge("nameplate1").point, "RIGHT", "left of the bar: anchored by its right edge")
    ns.settings.side = "RIGHT"
    ns.Threat.UpdateAll()
    eq(badge("nameplate1").point, "LEFT")
    ns.settings.enabled = false
    ns.Threat.UpdateAll()
    eq(badge("nameplate1").shown, false)
end)

test("a plate going away hides its text (the frame gets reused)", function()
    setup()
    threat.nameplate1 = { false, 1, 87 }
    ns.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    eq(badge("nameplate1").shown, true)
    ns.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    eq(badge("nameplate1").shown, false)
end)

test("the badge: solid dark background, threat-coloured border, readable text", function()
    setup()
    threat.nameplate1 = { true, 3, 100, 255 }
    ns.fire("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    local b = badge("nameplate1")
    eq(b.text.value, "255%")
    eq(b.border.color[2], 0, "border red, like the text")
    eq(b.bg.color[1] < 0.2 and b.bg.color[4] >= 0.85, true, "dark, nearly opaque fill")
    eq(b.text.flags, "OUTLINE")
    eq(b.width, 7 * 4 + 8, "fits the number")
    threat.nameplate1 = { false, 1, 5 }
    ns.Threat.UpdateAll()
    eq(b.width, 30, "never narrower than the minimum")
    eq(b.border.color[3], 0.47, "border follows the threat colour")
    threat.nameplate1 = { secret(false), secret(1), secret(64) }
    situation.nameplate1 = 1
    ns.Threat.UpdateAll() -- errors if a secret width were used
    eq(b.width, 38, "hidden number: a width that fits 999%")
    eq(b.border.color[3], 0.47, "hidden: border coloured by the game")
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
