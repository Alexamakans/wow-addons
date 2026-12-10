-- Offline tests for QuestSparkle. Run: luajit tests/run.lua (from quest-sparkle/)
local failures, passed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

local SECRET = {}
local cvars
local ns = { IsSecret = function(v) return v == SECRET end, state = { cvars = {} } }
_G.GetCVar = function(k) return cvars[k] end
_G.SetCVar = function(k, v) cvars[k] = tostring(v) end
for _, file in ipairs({ "Detect", "CVars" }) do
    assert(loadfile("QuestSparkle/" .. file .. ".lua"))("QuestSparkle", ns)
end

local function lines(...)
    local t = { { type = 0, leftText = "Pupellyverbos Port" } }
    for i = 1, select("#", ...), 2 do
        t[#t + 1] = { type = select(i, ...), leftText = select(i + 1, ...) }
    end
    return t
end
local is = ns.Detect.IsQuestObject
local NAME = "Pupellyverbos Port"

test("unfinished objective", function() eq(is(lines(17, "Grog", 8, "2/12 Pupellyverbos Port"), NAME), true) end)
test("finished objective", function() eq(is(lines(17, "Grog", 8, "12/12 Pupellyverbos Port"), NAME), false) end)
test("objective without a count", function() eq(is(lines(17, "Grog", 8, "Find the port"), NAME), true) end)
test("one of several unfinished", function()
    eq(is(lines(8, "3/3 A", 8, "0/1 B"), NAME), true)
end)
test("no objective line", function() eq(is(lines(17, "Grog"), NAME), false) end)
test("tooltip for another object is unknown", function()
    eq(is(lines(8, "2/12 Port"), "Mailbox"), nil)
end)
test("missing data is unknown", function()
    eq(is(nil, NAME), nil); eq(is(lines(), nil), nil)
end)
test("secret texts", function()
    eq(is(lines(8, "2/12 Port"), SECRET), nil)
    eq(is(lines(8, SECRET), NAME), false)
end)

test("cvars applied, originals restored", function()
    cvars = { SoftTargetInteract = "1", SoftTargetInteractArc = "0", SoftTargetInteractRange = "10",
              SoftTargetNameplateInteract = "1", SoftTargetTooltipInteract = "0" }
    ns.CVars.Apply()
    eq(cvars.SoftTargetInteract, "3"); eq(cvars.SoftTargetInteractArc, "2"); eq(cvars.SoftTargetTooltipInteract, "1")
    cvars.SoftTargetInteract = "1" -- another addon put back its own value
    ns.CVars.Apply()
    eq(cvars.SoftTargetInteract, "3")
    ns.CVars.Restore()
    eq(cvars.SoftTargetInteract, "1"); eq(cvars.SoftTargetInteractArc, "0"); eq(cvars.SoftTargetInteractRange, "10")
    eq(cvars.SoftTargetTooltipInteract, "0"); eq(cvars.SoftTargetNameplateInteract, "1")
    eq(next(ns.state.cvars), nil)
end)
test("number formats aren't changed", function()
    cvars = { SoftTargetInteract = "3.0", SoftTargetInteractArc = "2", SoftTargetInteractRange = "30",
              SoftTargetNameplateInteract = "1", SoftTargetTooltipInteract = "1" }
    ns.CVars.Apply()
    eq(cvars.SoftTargetInteract, "3.0"); eq(next(ns.state.cvars), nil)
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
