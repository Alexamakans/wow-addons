-- Offline tests for Fishing's one-key logic. Run: luajit tests/run.lua (from fishing/)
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
local ns, handlers, game, timers, now

local function fire(event, ...)
    for _, fn in ipairs(handlers[event] or {}) do fn(...) end
end

local function setup(opts)
    opts = opts or {}
    handlers, timers, now = {}, {}, 0
    game = {
        pole = opts.pole ~= false,
        skill = opts.skill or 120,
        bags = opts.bags or {},          -- itemID -> count
        lureMs = opts.lureMs,             -- nil: no lure on the pole
        combat = false,
        cvars = { softTargetInteract = "1", SoftTargetInteractArc = "0", SoftTargetInteractRange = "10",
                  Sound_EnableSFX = "1", Sound_SFXVolume = "0.5", Sound_MusicVolume = "0.4", Sound_AmbienceVolume = "0.6",
                  Sound_ListenerAtCharacter = "0", Sound_EnablePositionalLowPassFilter = "0" },
        bindings = {},                    -- key -> "CLICK <button>" or binding name
        fishingLoot = false,
        loot = {},
        looted = {},
    }
    ns = {
        settings = { enabled = true, key = "F", lures = true, autoLoot = true, splashBoost = true },
        state = { cvars = opts.savedCVars or {} },
        IsSecret = function() return false end,
        ItemName = function(id) return C_Item.GetItemNameByID(id) end,
        Print = function(msg) ns.printed[#ns.printed + 1] = msg end,
        Debug = function() end,
        On = function(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end,
        printed = {},
    }
    _G.UIParent = {}
    _G.CreateFrame = function(_, name)
        local f = { attrs = {}, name = name }
        function f:RegisterForClicks() end
        function f:SetAttribute(k, v) self.attrs[k] = v end
        function f:GetName() return self.name end
        return f
    end
    _G.GetInventoryItemID = function(_, slot) return slot == 16 and (game.pole and 6256 or 25) or nil end
    _G.C_Item = {
        GetItemInfoInstant = function(id) if id == 6256 then return id, "", "", "", 0, 2, 20 end return id, "", "", "", 0, 2, 7 end,
        GetItemCount = function(id) return game.bags[id] or 0 end,
        GetItemNameByID = function(id) return "Lure" .. id end,
    }
    _G.C_SkillInfo = { GetSkillLineInfoByID = function() return { rank = game.skill, modifier = 0, maxRank = 150 } end }
    _G.C_Spell = { GetSpellName = function(id) return (id == 7620 or id == 7731) and "Fishing" or "Other" end }
    _G.C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function() return game.lureMs and { remainingTimeMs = game.lureMs } or nil end }
    _G.C_Timer = {
        After = function(d, fn) table.insert(timers, { at = now + d, fn = fn }) end,
        NewTicker = function() end,
    }
    _G.GetTime = function() return now end
    _G.InCombatLockdown = function() return game.combat end
    _G.GetCVar = function(name) return game.cvars[name] end
    _G.SetCVar = function(name, value) game.cvars[name] = tostring(value) end
    _G.ClearOverrideBindings = function() game.bindings = {} end
    _G.SetOverrideBindingClick = function(_, _, key, buttonName) game.bindings[key] = "CLICK " .. buttonName end
    _G.SetOverrideBinding = function(_, _, key, action) game.bindings[key] = action end
    _G.IsFishingLoot = function() return game.fishingLoot end
    _G.GetNumLootItems = function() return #game.loot end
    _G.GetLootSlotInfo = function(i) local l = game.loot[i]; return 0, l.name, l.quantity end
    _G.GetLootSlotLink = function(i) return "[" .. game.loot[i].name .. "]" end
    _G.LootSlot = function(i) game.looted[#game.looted + 1] = i end
    assert(loadfile("Fishing/Stats.lua"))("Fishing", ns)
    assert(loadfile("Fishing/Fishing.lua"))("Fishing", ns)
    ns.Fishing:Refresh()
end

local function advance(seconds)
    now = now + seconds
    for i = #timers, 1, -1 do
        if timers[i].at <= now then local t = table.remove(timers, i); t.fn() end
    end
end
local function button() return ns.Fishing._Button() end
local function cast() fire("UNIT_SPELLCAST_CHANNEL_START", "player", "guid", 7731) end
local function lineIn() fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "guid", 7731) end
local function catch(items)
    game.fishingLoot, game.loot = true, items
    fire("LOOT_READY", false)
    game.fishingLoot = false
end

-- Tests -------------------------------------------------------------------------------

test("key is left alone without a fishing pole", function()
    setup({ pole = false })
    eq(game.bindings.F, nil)
    eq(game.cvars.softTargetInteract, "1")
end)
test("pole equipped: key casts Fishing", function()
    setup({})
    eq(game.bindings.F, "CLICK FishingKeyButton")
    eq(button().attrs.type, "spell"); eq(button().attrs.spell, "Fishing")
end)
test("unknown Fishing: key is left alone", function()
    setup({ skill = 0 })
    eq(game.bindings.F, nil)
end)
test("no lure on the pole: key puts on the best lure the skill allows", function()
    setup({ skill = 80, bags = { [6533] = 2, [6530] = 3, [6529] = 5 } })
    eq(button().attrs.type, "macro")
    eq(button().attrs.macrotext, "/use item:6530\n/use 16", "Attractor needs 100 skill")
end)
test("lure already on: key casts", function()
    setup({ bags = { [6530] = 3 }, lureMs = 300000 })
    eq(button().attrs.type, "spell")
end)
test("lures off: key casts", function()
    setup({ bags = { [6530] = 3 } })
    ns.settings.lures = false
    ns.Fishing:Refresh()
    eq(button().attrs.type, "spell")
end)
test("lure ran out: warns once and switches the key to the lure", function()
    setup({ bags = { [6529] = 1 }, lureMs = 1000 })
    ns.Fishing:Tick()
    eq(button().attrs.type, "spell")
    game.lureMs = nil
    ns.Fishing:Tick(); ns.Fishing:Tick()
    eq(#ns.printed, 1)
    eq(button().attrs.macrotext, "/use item:6529\n/use 16")
end)
test("line out: key reels in, then casts again", function()
    setup({})
    cast()
    eq(game.bindings.F, "INTERACTTARGET")
    lineIn()
    eq(game.bindings.F, "CLICK FishingKeyButton")
end)
test("other channels don't change the key", function()
    setup({})
    fire("UNIT_SPELLCAST_CHANNEL_START", "player", "guid", 1)
    eq(game.bindings.F, "CLICK FishingKeyButton")
end)
test("combat clears the key; it comes back after", function()
    setup({})
    fire("PLAYER_REGEN_DISABLED")
    game.combat = true
    eq(game.bindings.F, nil)
    ns.Fishing:Refresh()
    eq(game.bindings.F, nil, "no rebinding in combat")
    game.combat = false
    fire("PLAYER_REGEN_ENABLED")
    eq(game.bindings.F, "CLICK FishingKeyButton")
end)
test("changing the key moves the binding", function()
    setup({})
    ns.settings.key = "G"
    ns.Fishing:Refresh()
    eq(game.bindings.F, nil); eq(game.bindings.G, "CLICK FishingKeyButton")
end)
test("cvars are set while armed and restored after", function()
    setup({})
    eq(game.cvars.softTargetInteract, "3"); eq(game.cvars.Sound_MusicVolume, "0"); eq(game.cvars.Sound_SFXVolume, "1")
    eq(game.cvars.Sound_ListenerAtCharacter, "1"); eq(game.cvars.Sound_EnablePositionalLowPassFilter, "1")
    game.pole = false
    fire("PLAYER_EQUIPMENT_CHANGED", 16, true)
    eq(game.cvars.softTargetInteract, "1"); eq(game.cvars.Sound_MusicVolume, "0.4"); eq(game.cvars.Sound_SFXVolume, "0.5")
    eq(game.cvars.Sound_ListenerAtCharacter, "0"); eq(game.cvars.Sound_EnablePositionalLowPassFilter, "0")
    eq(next(ns.state.cvars), nil, "nothing left to restore")
end)
test("splash boost off restores sound but keeps interact", function()
    setup({})
    ns.settings.splashBoost = false
    ns.Fishing:Refresh()
    eq(game.cvars.Sound_MusicVolume, "0.4"); eq(game.cvars.softTargetInteract, "3")
end)
test("reload while armed keeps the original cvars", function()
    setup({})
    local saved = ns.state.cvars
    -- Reload: the client keeps the changed cvars, saved variables keep the originals.
    local cvars = game.cvars
    setup({ savedCVars = saved })
    for k, v in pairs(cvars) do game.cvars[k] = v end
    ns.Fishing:Refresh()
    game.pole = false
    ns.Fishing:Refresh()
    eq(game.cvars.Sound_MusicVolume, "0.4"); eq(game.cvars.softTargetInteract, "1")
end)
test("crash leftovers are restored at login without a pole", function()
    setup({ pole = false, savedCVars = { Sound_MusicVolume = "0.9" } })
    eq(game.cvars.Sound_MusicVolume, "0.9")
end)
test("logout restores cvars", function()
    setup({})
    fire("PLAYER_LOGOUT")
    eq(game.cvars.softTargetInteract, "1")
end)
test("fishing loot is auto-looted and counted once", function()
    setup({})
    cast(); lineIn()
    catch({ { name = "Raw Brilliant Smallfish", quantity = 1 }, { name = "Oily Blackmouth", quantity = 2 } })
    eq(#game.looted, 2)
    fire("LOOT_READY", false) -- LOOT_READY can fire twice
    local s = ns.Stats:Get()
    eq(s.casts, 1); eq(s.catches, 1)
    eq(s.items["Oily Blackmouth"].count, 2)
end)
test("auto-loot off or client auto-loot: addon doesn't loot", function()
    setup({})
    ns.settings.autoLoot = false
    cast(); lineIn(); catch({ { name = "Fish", quantity = 1 } })
    eq(#game.looted, 0)
    ns.settings.autoLoot = true
    cast(); lineIn()
    game.fishingLoot, game.loot = true, { { name = "Fish", quantity = 1 } }
    fire("LOOT_READY", true)
    eq(#game.looted, 0)
end)
test("casts without loot count as got away", function()
    setup({})
    cast(); lineIn(); advance(3)
    cast(); lineIn(); catch({ { name = "Fish", quantity = 1 } }); advance(3)
    local s = ns.Stats:Get()
    eq(s.casts, 2); eq(s.catches, 1); eq(s.missed, 1)
end)
test("lure that runs out in combat is reported after combat", function()
    setup({ bags = { [6529] = 1 }, lureMs = 1000 })
    ns.Fishing:Tick()
    fire("PLAYER_REGEN_DISABLED"); game.combat = true
    game.lureMs = nil
    ns.Fishing:Tick()
    eq(#ns.printed, 0)
    game.combat = false; fire("PLAYER_REGEN_ENABLED")
    ns.Fishing:Tick()
    eq(#ns.printed, 1)
end)
test("recasting right after a fish got away still counts it", function()
    setup({})
    cast(); lineIn(); advance(0.5)
    cast(); lineIn(); advance(0.5)
    cast(); lineIn(); catch({ { name = "Fish", quantity = 1 } }); advance(3)
    local s = ns.Stats:Get()
    eq(s.casts, 3); eq(s.catches, 1); eq(s.missed, 2)
end)
test("loot that arrives late is a catch, not a miss", function()
    setup({})
    cast(); lineIn(); advance(3)
    eq(ns.Stats:Get().missed, 1)
    catch({ { name = "Fish", quantity = 1 } })
    catch({ { name = "Fish", quantity = 1 } }) -- duplicate LOOT_READY
    local s = ns.Stats:Get()
    eq(s.missed, 0); eq(s.catches, 1); eq(s.items.Fish.count, 1)
end)
test("cvars reported in another number format aren't set again", function()
    setup({})
    local sets = 0
    local set = _G.SetCVar
    _G.SetCVar = function(...) sets = sets + 1; set(...) end
    game.cvars.Sound_SFXVolume = "1.0"
    ns.Fishing:Tick()
    eq(sets, 0)
end)
test("events before settings load are ignored", function()
    setup({})
    ns.settings = nil
    ns.Fishing:Refresh()
end)
test("status line", function()
    setup({ bags = { [6529] = 1 } })
    eq(ns.Fishing:Status(), "press F to fish; skill 120/150; no lure (best in bags: Lure6529)")
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
