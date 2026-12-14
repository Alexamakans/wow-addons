-- luajit tests/run.lua (from buff-glow/): glows against stubbed action bars and buffs.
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
local ns, game, buttons, handlers, printed

local SPELLS = { [1459] = "Arcane Intellect", [1460] = "Arcane Intellect", [168] = "Frost Armor",
    [133] = "Fireball", [5277] = "Evasion", [2457] = "Battle Stance" }

local function anim()
    return { playing = false, Play = function(self) self.playing = true end, Stop = function(self) self.playing = false end }
end

local function newButton(action)
    local b = { action = action, visible = true, scripts = {} }
    function b:IsVisible() return self.visible end
    function b:GetSize() return 40, 40 end
    function b:HookScript(name, fn) self.scripts[name] = fn end
    return b
end

local function glowOf(button) return button.glow and button.glow.shown or false end

local function setup(opts)
    opts = opts or {}
    handlers, printed = {}, {}
    game = {
        now = 1000, combat = false, dead = false,
        -- action slot -> { kind, id }
        actions = { [1] = { "spell", 1459 }, [2] = { "spell", 168 }, [3] = { "spell", 133 },
                    [4] = { "macro", 7 }, [5] = { "item", 13447 }, [6] = { "spell", 5277 }, [7] = { "spell", 2457 } },
        macros = { [7] = 1460 },
        items = { [13447] = "Elixir of the Sages" },
        auras = {}, -- list of { name, duration, expirationTime }
        mods = false,
    }
    buttons = {}
    for slot = 1, 8 do buttons[slot] = newButton(slot) end
    _G.print = function(msg) printed[#printed + 1] = msg end
    _G.issecretvalue = function(v) return v == SECRET end
    _G.ActionBarButtonEventsFrame = { frames = buttons }
    _G.HasAction = function(a) return game.actions[a] ~= nil end
    _G.GetActionInfo = function(a) local x = game.actions[a]; return x[1], x[2] end
    _G.GetMacroSpell = function(id) return game.macros[id] end
    _G.C_Item = { GetItemSpell = function(id) return game.items[id] end }
    _G.C_Spell = { GetSpellName = function(id) return SPELLS[id] end }
    -- Like the game: asking for an aura while auras are hidden is an error.
    _G.C_Secrets = { ShouldAurasBeSecret = function() return game.aurasSecret end,
        ShouldUnitAuraIndexBeSecret = function() return game.aurasSecret end }
    _G.C_UnitAuras = { GetAuraDataByIndex = function(_, i)
        if game.aurasSecret then error("Auras cannot be accessed when secret while tainted") end
        return game.auras[i]
    end }
    _G.GetTime = function() return game.now end
    _G.InCombatLockdown = function() return game.combat end
    _G.UnitAffectingCombat = function() return game.combat end
    _G.UnitIsDeadOrGhost = function() return game.dead end
    _G.IsControlKeyDown = function() return game.mods end
    _G.IsAltKeyDown = function() return game.mods end
    _G.IsShiftKeyDown = function() return game.mods end
    _G.GameTooltip = { lines = {}, IsOwned = function() return true end,
        AddLine = function(self, t) self.lines[#self.lines + 1] = t end, Show = function() end }
    _G.C_Timer = { NewTicker = function() end }
    _G.BuffGlowSettings, _G.BuffGlowData = opts.settings, opts.data
    local onEvent
    _G.CreateFrame = function(_, _, parent, template)
        if template == "ActionButtonSpellAlertTemplate" then
            local g = { shown = false, ProcStartAnim = anim(), ProcLoop = anim() }
            function g:SetSize() end
            function g:SetPoint() end
            function g:Show() self.shown = true end
            function g:Hide() self.shown = false end
            function g:IsShown() return self.shown end
            parent.glow = g
            return g
        end
        return { RegisterEvent = function() end, SetScript = function(_, _, fn) onEvent = fn end }
    end
    ns = {}
    for _, file in ipairs({ "Common", "Core", "Glow" }) do
        assert(loadfile("BuffGlow/" .. file .. ".lua"))("BuffGlow", ns)
    end
    _G.SlashCmdList = {}
    assert(loadfile("BuffGlow/Commands.lua"))("BuffGlow", ns)
    ns.fire = function(event, ...) onEvent(nil, event, ...) end
    ns.fire("ADDON_LOADED", "BuffGlow")
    ns.fire("PLAYER_LOGIN")
end

local function buff(name, duration, left)
    return { name = name, duration = duration, expirationTime = left and (game.now + left) or 0 }
end

test("nothing glows until a buff has been seen", function()
    setup()
    for slot = 1, 8 do eq(glowOf(buttons[slot]), false, "slot " .. slot) end
end)

test("a buff is learned from your bar, then glows when it's gone", function()
    setup()
    game.auras = { buff("Arcane Intellect", 1800, 1700), buff("Frost Armor", 1800, 1700) }
    ns.fire("UNIT_AURA", "player")
    eq(ns.data.learned["Arcane Intellect"], true)
    eq(glowOf(buttons[1]), false, "still on")
    game.auras = { buff("Frost Armor", 1800, 1700) }
    ns.fire("UNIT_AURA", "player")
    eq(glowOf(buttons[1]), true, "AI gone: spell button glows")
    eq(glowOf(buttons[4]), true, "and the macro that casts it")
    eq(buttons[1].glow.ProcStartAnim.playing, true, "plays the proc animation")
    eq(glowOf(buttons[2]), false, "Frost Armor still on")
    eq(glowOf(buttons[3]), false, "Fireball isn't a buff")
end)

test("glows when running out, with the threshold from the options", function()
    setup()
    game.auras = { buff("Arcane Intellect", 1800, 90) }
    ns.fire("UNIT_AURA", "player")
    eq(glowOf(buttons[1]), false, "90s left, threshold 60")
    game.now = game.now + 31 -- 59s left; no event, the ticker catches it
    ns.Glow.Update()
    eq(glowOf(buttons[1]), true)
    ns.settings.expiringSeconds = 0
    ns.Glow.Update()
    eq(glowOf(buttons[1]), false, "0: only once it's gone")
end)

test("short and permanent auras are never learned", function()
    setup()
    game.auras = { buff("Evasion", 15, 10), buff("Battle Stance", 0) }
    ns.fire("UNIT_AURA", "player")
    eq(ns.data.learned.Evasion, nil)
    eq(ns.data.learned["Battle Stance"], nil)
    game.auras = {}
    ns.fire("UNIT_AURA", "player")
    eq(glowOf(buttons[6]), false); eq(glowOf(buttons[7]), false)
end)

test("items count by their use effect's name", function()
    setup()
    game.items[13447] = "Greater Intellect"
    game.auras = { buff("Greater Intellect", 3600, 3000) }
    ns.fire("UNIT_AURA", "player")
    game.auras = {}
    ns.fire("UNIT_AURA", "player")
    eq(glowOf(buttons[5]), true)
end)

test("no glow in combat, when dead, when off, or while buffs are hidden", function()
    setup({ data = { learned = { ["Arcane Intellect"] = true } } })
    ns.Glow.Update()
    eq(glowOf(buttons[1]), true)
    game.combat = true; ns.fire("PLAYER_REGEN_DISABLED")
    eq(glowOf(buttons[1]), false, "combat")
    game.combat = false; ns.fire("PLAYER_REGEN_ENABLED")
    eq(glowOf(buttons[1]), true, "back after combat")
    game.dead = true; ns.Glow.Update()
    eq(glowOf(buttons[1]), false, "dead"); game.dead = false
    ns.settings.enabled = false; ns.Glow.Update()
    eq(glowOf(buttons[1]), false, "off"); ns.settings.enabled = true
    game.auras = { { name = SECRET, duration = 1, expirationTime = 1 } }
    ns.Glow.Update()
    eq(glowOf(buttons[1]), false, "hidden buffs")
    game.auras = {}; game.aurasSecret = true
    ns.Glow.Update()
    eq(glowOf(buttons[1]), false, "auras the game won't let addons read")
end)

test("hover + Ctrl+Alt+Shift blacklists the button's buff", function()
    setup({ data = { learned = { ["Arcane Intellect"] = true } } })
    ns.Glow.Update()
    local b = buttons[4] -- the macro casting Arcane Intellect
    b.scripts.OnEnter(b)
    assert(GameTooltip.lines[1]:find("Ctrl%+Alt%+Shift"), "tooltip explains it")
    game.mods = false; ns.fire("MODIFIER_STATE_CHANGED")
    eq(ns.filter:Allows("Arcane Intellect"), true, "not all three held")
    game.mods = true; ns.fire("MODIFIER_STATE_CHANGED")
    eq(ns.filter:Allows("Arcane Intellect"), false)
    eq(glowOf(buttons[1]), false, "every button for that buff stops glowing")
    b.scripts.OnLeave(b)
    -- Not hovering anything: the modifiers do nothing.
    ns.filter:SetAllowed("Arcane Intellect", true)
    ns.fire("MODIFIER_STATE_CHANGED")
    eq(ns.filter:Allows("Arcane Intellect"), true)
end)

test("the blacklist commands", function()
    setup({ data = { learned = { ["Arcane Intellect"] = true, ["Frost Armor"] = true } } })
    SlashCmdList.BUFFGLOW("ignore frost armor")
    eq(ns.data.filter.names["Frost Armor"], true, "matches the saved name's case")
    SlashCmdList.BUFFGLOW("unignore FROST ARMOR")
    eq(ns.data.filter.names["Frost Armor"], nil)
    SlashCmdList.BUFFGLOW("forget arcane intellect")
    eq(ns.data.learned["Arcane Intellect"], nil)
    SlashCmdList.BUFFGLOW("")
    SlashCmdList.BUFFGLOW("nonsense")
end)

test("the old ignore list becomes the block list", function()
    setup({ data = { learned = { ["Frost Armor"] = true }, ignored = { ["Frost Armor"] = true } } })
    eq(ns.data.ignored, nil)
    eq(ns.data.filter.mode, "block")
    eq(ns.filter:Allows("frost armor"), false)
end)

test("allow mode: only listed buffs glow", function()
    setup({ data = { learned = { ["Arcane Intellect"] = true, ["Frost Armor"] = true },
        filter = { mode = "allow", names = { ["Frost Armor"] = true } } } })
    ns.Glow.Update()
    eq(glowOf(buttons[1]), false, "Arcane Intellect isn't on the allow list")
    ns.filter:SetAllowed("Arcane Intellect", true)
    eq(glowOf(buttons[1]), true, "allowing it updates the glow")
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
