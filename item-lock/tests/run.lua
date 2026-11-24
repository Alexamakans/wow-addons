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


-- Bags: a stub client with one bag frame and one locked item in slot 1.
local game
local function newRegion()
    local r = { shown = true }
    function r:SetShown(v) self.shown = v and true or false end
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:IsShown() return self.shown end
    local noop = function() end
    for _, m in ipairs({ "SetAllPoints", "SetFrameLevel", "RegisterForClicks", "SetScript", "SetPassThroughButtons",
        "SetPropagateMouseMotion", "SetTexture", "SetSize", "SetPoint", "RegisterEvent" }) do r[m] = noop end
    return r
end
local function setupBags()
    game = { combat = false, merchantShown = false, items = { [1] = 2589 } }
    _G.print = function() end
    _G.ItemLockSettings, _G.ItemLockItems = nil, { [2589] = true }
    local onEvent
    _G.CreateFrame = function()
        local f = newRegion()
        f.SetScript = function(_, name, fn) if name == "OnEvent" then onEvent = fn end end
        return f
    end
    _G.InCombatLockdown = function() return game.combat end
    _G.MerchantFrame = { IsShown = function() return game.merchantShown end }
    _G.C_Container = { GetContainerItemID = function(_, slot) return game.items[slot] end }
    _G.hooksecurefunc = function(t, name, fn) local o = t[name]; t[name] = function(...) o(...); fn(...) end end
    _G.EventRegistry, _G.TooltipDataProcessor = nil, nil
    local button = newRegion()
    button.GetBagID = function() return 0 end
    button.GetID = function() return 1 end
    button.GetFrameLevel = function() return 1 end
    button.OnModifiedClick = function() end
    button.CreateTexture = function() return newRegion() end
    local frame = newRegion()
    frame.UpdateItems = function() end
    frame.EnumerateValidItems = function() return ipairs({ button }) end
    _G.ContainerFrameUtil_EnumerateContainerFrames = function() error("taints the bags") end
    _G.ContainerFrameContainer = { ContainerFrames = { frame } }
    ns = {}
    for _, file in ipairs({ "Common", "Core", "Locks", "Bags" }) do
        assert(loadfile("ItemLock/" .. file .. ".lua"))("ItemLock", ns)
    end
    ns.fire = function(event, ...) onEvent(nil, event, ...) end
    ns.fire("ADDON_LOADED", "ItemLock")
    return button
end

test("shield goes up on MERCHANT_SHOW even before the merchant frame shows", function()
    local button = setupBags()
    ns.fire("MERCHANT_SHOW")
    eq(button.ItemLockShield and button.ItemLockShield:IsShown(), true)
    eq(button.ItemLockIcon:IsShown(), true, "padlock")
end)

test("closing the vendor in combat drops the shields", function()
    local button = setupBags()
    game.merchantShown = true
    ns.fire("MERCHANT_SHOW")
    game.combat = true
    game.merchantShown = false
    ns.fire("MERCHANT_CLOSED")
    eq(button.ItemLockShield:IsShown(), false)
end)

test("a shield skipped in combat appears once combat ends", function()
    local button = setupBags()
    game.combat = true
    game.merchantShown = true
    ns.fire("MERCHANT_SHOW")
    eq(button.ItemLockShield, nil, "not created in combat")
    game.combat = false
    ns.fire("PLAYER_REGEN_ENABLED")
    eq(button.ItemLockShield and button.ItemLockShield:IsShown(), true)
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
