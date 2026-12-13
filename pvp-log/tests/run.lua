-- luajit tests/run.lua (from pvp-log/): the log, summary and saved data.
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

local ns, now, onEvent

local function setup(saved)
    _G.print = function() end
    _G.PvPLogSettings = nil
    _G.PvPLogDB = saved
    now = 1000
    _G.GetTime = function() return now end
    _G.GetServerTime = function() return now end
    _G.C_Timer = { After = function() end }
    local errors = {}
    _G.geterrorhandler = function() return function(err) errors[#errors + 1] = err end end
    _G.CreateFrame = function()
        return { RegisterEvent = function() end, Hide = function() end, SetShown = function() end,
            SetScript = function(_, name, fn) if name == "OnEvent" then onEvent = fn end end }
    end
    ns = {}
    for _, file in ipairs({ "Common", "Core", "Summary", "Log" }) do
        assert(loadfile("PvPLog/" .. file .. ".lua"))("PvPLog", ns)
    end
    -- The settings UI is the game's; the options window is covered by shared/tests.
    for _, m in ipairs({ "Begin", "Checkbox", "End" }) do ns.Options[m] = function() end end
    local raw = onEvent
    onEvent = function(...)
        raw(...)
        if #errors > 0 then error(errors[1], 0) end
    end
    onEvent(nil, "ADDON_LOADED", "PvPLog")
end

test("a fresh load creates an empty PvPLogDB", function()
    setup()
    eq(PvPLogDB, ns.db)
    eq(PvPLogDB.version, 1)
    eq(next(PvPLogDB.encounters), nil)
    eq(next(PvPLogDB.tallies), nil)
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
