-- luajit tests/run.lua (from item-lock/): the lock store.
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

local ns

local function setup(saved)
    _G.print = function() end
    _G.ItemLockSettings = nil
    _G.ItemLockItems = saved
    local onEvent
    _G.CreateFrame = function()
        return { RegisterEvent = function() end, Hide = function() end, SetShown = function() end,
            SetScript = function(_, name, fn) if name == "OnEvent" then onEvent = fn end end }
    end
    ns = {}
    for _, file in ipairs({ "Common", "Core", "Locks" }) do
        assert(loadfile("ItemLock/" .. file .. ".lua"))("ItemLock", ns)
    end
    ns.fire = function(event, ...) onEvent(nil, event, ...) end
    eq(ns.Locks:IsLocked(1), false, "before load")
    ns.fire("ADDON_LOADED", "ItemLock")
end

test("toggle locks and unlocks", function()
    setup()
    eq(ns.Locks:Toggle(2589), true)
    eq(ns.Locks:IsLocked(2589), true)
    eq(ns.Locks:Toggle(2589), false)
    eq(ns.Locks:IsLocked(2589), false)
    eq(ItemLockItems[2589], nil, "unlock removes the key")
end)

test("list is sorted and counted", function()
    setup()
    ns.Locks:Set(10, true)
    ns.Locks:Set(3, true)
    local list = ns.Locks:List()
    eq(#list, 2); eq(list[1], 3); eq(list[2], 10)
    eq(ns.Locks:Count(), 2)
end)

test("nil item IDs are ignored", function()
    setup()
    eq(ns.Locks:IsLocked(nil), false)
    eq(ns.Locks:Toggle(nil), false)
    eq(ns.Locks:Count(), 0)
end)

test("OnChange runs once per real change", function()
    setup()
    local n = 0
    ns.Locks:OnChange(function() n = n + 1 end)
    ns.Locks:Set(7, false)
    eq(n, 0, "unlocking an unlocked item")
    ns.Locks:Set(7, true)
    ns.Locks:Set(7, true)
    eq(n, 1, "locking twice")
    ns.Locks:Toggle(7)
    eq(n, 2, "toggle")
end)

test("saved locks survive a reload", function()
    setup({ [5] = true })
    eq(ns.Locks:IsLocked(5), true)
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
