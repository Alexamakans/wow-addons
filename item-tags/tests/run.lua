-- luajit tests/run.lua (from item-tags/): the tag store, borders and paint mode.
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

local ns, Tags

local function load(files, saved)
    _G.print = function() end
    _G.ItemTagsSettings = nil
    _G.ItemTagsData = saved
    local onEvent
    _G.CreateFrame = _G.CreateFrame or function()
        return { RegisterEvent = function() end, Hide = function() end, SetShown = function() end,
            SetScript = function(_, name, fn) if name == "OnEvent" then onEvent = fn end end }
    end
    local create = _G.CreateFrame
    _G.CreateFrame = function(...)
        local f = create(...)
        local set = f.SetScript
        f.SetScript = function(self, name, fn) if name == "OnEvent" then onEvent = fn end; return set(self, name, fn) end
        return f
    end
    ns = {}
    for _, file in ipairs(files) do
        assert(loadfile("ItemTags/" .. file .. ".lua"))("ItemTags", ns)
    end
    _G.CreateFrame = create
    ns.fire = function(event, ...) onEvent(nil, event, ...) end
    ns.fire("ADDON_LOADED", "ItemTags")
    Tags = ns.Tags
end

local function setup(saved)
    _G.CreateFrame = nil
    load({ "Common", "Core", "Tags" }, saved)
end

local function names()
    local out = {}
    for _, t in ipairs(Tags:List()) do out[#out + 1] = t.name end
    return table.concat(out, ",")
end

test("defaults on first load", function()
    setup(nil)
    eq(names(), "Crafting,Vendor,AH")
    local list = Tags:List()
    eq(list[1].color, "FFFFD100"); eq(list[2].color, "FFFF2020"); eq(list[3].color, "FF20FF20")
end)

test("deleted defaults stay deleted", function()
    setup({ tags = {}, nextID = 4, items = {} })
    eq(#Tags:List(), 0)
end)

test("paint toggles and REMOVE clears", function()
    setup(nil)
    Tags:Paint(2589, 2)
    eq(Tags:ItemTag(2589).name, "Vendor")
    Tags:Paint(2589, 2)
    eq(Tags:ItemTag(2589), nil, "same tag again removes it")
    Tags:Paint(2589, 1)
    Tags:Paint(2589, Tags.REMOVE)
    eq(Tags:ItemTag(2589), nil, "REMOVE")
    Tags:Paint(2589, 1)
    Tags:Paint(2589, 3)
    eq(Tags:ItemTag(2589).name, "AH", "repaint replaces")
end)

test("deleting a tag untags its items", function()
    setup(nil)
    Tags:Paint(1, 2); Tags:Paint(2, 2)
    eq(Tags:ItemCount(2), 2)
    Tags:Delete(2)
    eq(Tags:ItemTag(1), nil); eq(Tags:ItemTag(2), nil)
    eq(next(ItemTagsData.items), nil)
    eq(names(), "Crafting,AH")
end)

test("dangling tag IDs are pruned on load", function()
    setup({ tags = { { id = 1, name = "A", color = "FFFFFFFF" } }, nextID = 2, items = { [5] = 1, [6] = 9 } })
    eq(ItemTagsData.items[6], nil)
    eq(Tags:ItemTag(5).name, "A")
end)

test("IDs are never reused", function()
    setup(nil)
    eq(Tags:Add("X", "FFFFFFFF"), 4)
    Tags:Delete(4)
    eq(Tags:Add("Y", "FFFFFFFF"), 5)
end)

test("rename rejects blank names", function()
    setup(nil)
    eq(Tags:Rename(1, "   "), false)
    eq(Tags:Get(1).name, "Crafting")
    eq(Tags:Rename(1, " Mats "), true)
    eq(Tags:Get(1).name, "Mats")
end)

test("OnChange fires on real changes only", function()
    setup(nil)
    local n = 0
    Tags:OnChange(function() n = n + 1 end)
    Tags:Paint(nil, 1)
    eq(n, 0, "nil item")
    Tags:SetItemTag(7, 1)
    Tags:SetItemTag(7, 1)
    eq(n, 1, "same tag twice")
    Tags:Add("Z", "FFFFFFFF")
    eq(n, 2, "add")
end)

test("NextColor skips used colours", function()
    setup(nil)
    local c = Tags:NextColor()
    Tags:Add("A", c)
    eq(Tags:NextColor() ~= c, true)
end)

test("ColorHex", function()
    setup(nil)
    eq(Tags.ColorHex(1, 0.5, 0), "FFFF8000")
end)

-- Bags: a stub client with one bag frame and item 2589 in slot 1.
local game
local function newRegion()
    local r = { shown = true, scripts = {} }
    function r:SetShown(v) self.shown = v and true or false end
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:IsShown() return self.shown end
    function r:SetScript(name, fn) self.scripts[name] = fn end
    function r:GetFrameLevel() return 1 end
    function r:GetParent() return self.parent end
    function r:SetParent(p) self.parent = p end
    function r:IsVisible() return self.shown and (self.parent == nil or self.parent:IsVisible()) end
    function r:SetPropagateKeyboardInput(v) self.propagate = v end
    function r:GetPropagateKeyboardInput() return self.propagate end
    function r:EnableKeyboard(v) self.keyboard = v end
    function r:SetText(t) self.text = t end
    function r:SetTextColor() end
    function r:SetColorTexture(cr, cg, cb)
        local function f(v) return tostring(math.floor(v * 100 + 0.5) / 100) end
        self.color = f(cr) .. "," .. f(cg) .. "," .. f(cb)
    end
    function r:SetVertexColor(cr, cg, cb)
        local function f(v) return tostring(math.floor(v * 100 + 0.5) / 100) end
        self.tint = f(cr) .. "," .. f(cg) .. "," .. f(cb)
    end
    function r:CreateTexture() return newRegion() end
    function r:CreateFontString() return newRegion() end
    local noop = function() end
    for _, m in ipairs({ "SetAllPoints", "SetFrameLevel", "RegisterForClicks", "SetPropagateMouseMotion",
        "SetSize", "SetFrameStrata", "SetBackdrop", "SetBackdropColor", "SetJustifyH", "GetStringWidth", "SetPoint", "ClearAllPoints", "SetHeight", "SetWidth",
        "RegisterEvent", "HookScript", "SetBackdropBorderColor", "SetTexture", "SetDesaturated",
        "SetTexCoord", "SetPushedTexture", "SetHighlightTexture", "SetupMenu", "GenerateMenu" }) do r[m] = noop end
    return r
end
local function setupBags(files, prepare)
    game = { combat = false, items = { [1] = 2589 } }
    _G.InCombatLockdown = function() return game.combat end
    _G.C_Timer = { After = function(_, fn) fn() end }
    _G.GetCursorPosition = function() return 100, 100 end
    _G.UIParent = newRegion()
    _G.UIParent.GetEffectiveScale = function() return 1 end
    _G.C_Container = { GetContainerItemID = function(_, slot) return game.items[slot] end }
    _G.hooksecurefunc = function(t, name, fn) local o = t[name]; t[name] = function(...) o(...); fn(...) end end
    _G.EventRegistry, _G.TooltipDataProcessor = nil, nil
    -- Calling these first taints every bag open after (they cache a frame list).
    _G.ContainerFrameUtil_GetShownFrameForID = function() error("taints the bags") end
    _G.ContainerFrameUtil_EnumerateContainerFrames = function() error("taints the bags") end
    local button = newRegion()
    button.GetBagID = function() return 0 end
    button.GetID = function() return 1 end
    button.CreateTexture = function() return newRegion() end
    local frame = newRegion()
    frame.UpdateItems = function() end
    frame.EnumerateValidItems = function() return ipairs({ button }) end
    frame.MatchesBagID = function(_, id) return id == 0 end
    _G.ContainerFrameContainer = { ContainerFrames = { frame } }
    _G.CreateFrame = function(_, _, parent)
        local f = newRegion()
        f.parent = parent
        return f
    end
    if prepare then prepare(frame) end
    load(files, nil)
    ns.BagSlots.Refresh()
    return button, frame
end

local function borderShown(button)
    return button.ItemTagsBorder ~= nil and button.ItemTagsBorder:IsShown()
end

test("border follows the tag", function()
    local button = setupBags({ "Common", "Core", "Tags", "Bags" })
    eq(borderShown(button), false, "untagged")
    Tags:Paint(2589, 2)
    eq(borderShown(button), true, "tagged")
    eq(button.ItemTagsBorder.tint, "1,0.13,0.13", "tinted in the tag's colour")
    Tags:Paint(2589, 2)
    eq(borderShown(button), false, "untagged again")
end)

test("the border option hides borders", function()
    local button = setupBags({ "Common", "Core", "Tags", "Bags" })
    Tags:Paint(2589, 2)
    ns.settings.showBorders = false
    ns.Bags:Refresh()
    eq(borderShown(button), false)
end)

local PAINT = { "Common", "Core", "Tags", "Bags", "Paint" }

test("clicking a cover paints", function()
    local button = setupBags(PAINT)
    ns.Paint:Start(2)
    eq(ns.Paint:Brush(), 2)
    local cover = button.ItemTagsCover
    eq(cover and cover:IsShown(), true, "cover shown")
    cover.scripts.OnClick(cover, "LeftButton")
    eq(Tags:ItemTag(2589).name, "Vendor")
end)

test("combat ends paint mode and hides covers", function()
    local button = setupBags(PAINT)
    ns.Paint:Start(2)
    ns.fire("PLAYER_REGEN_DISABLED")
    eq(ns.Paint:Brush(), nil)
    eq(button.ItemTagsCover:IsShown(), false)
end)

test("deleting the brush's tag ends paint mode", function()
    local button = setupBags(PAINT)
    ns.Paint:Start(2)
    Tags:Delete(2)
    eq(ns.Paint:Brush(), nil)
    eq(button.ItemTagsCover:IsShown(), false)
end)

test("no covers are made in combat", function()
    local button = setupBags(PAINT)
    game.combat = true
    ns.Paint:Start(2)
    eq(ns.Paint:Brush(), nil)
    eq(button.ItemTagsCover, nil)
end)

test("stopping hides the covers", function()
    local button = setupBags(PAINT)
    ns.Paint:Start(Tags.REMOVE)
    ns.Paint:Stop()
    eq(ns.Paint:Brush(), nil)
    eq(button.ItemTagsCover:IsShown(), false)
end)

test("closing the bag stops tagging, without hooking the bag frame's scripts", function()
    local callbacks, hooked = {}, {}
    local _, frame = setupBags({ "Common", "Core", "Tags", "Bags", "Paint" }, function(f)
        -- Script hooks on Blizzard's bag frames taint the bags Blizzard opens next.
        f.HookScript = function(_, name) hooked[#hooked + 1] = name end
        _G.EventRegistry = { RegisterCallback = function(_, event, fn, owner)
            callbacks[event] = callbacks[event] or {}
            table.insert(callbacks[event], function(...) fn(owner, ...) end)
        end }
    end)
    local function fire(event, ...) for _, fn in ipairs(callbacks[event] or {}) do fn(...) end end
    eq(#hooked, 0, "no script hooks on bag frames")
    fire("ContainerFrame.OpenBag", frame)
    ns.Paint:Start(2)
    local tick = ns.Paint.label.scripts.OnUpdate
    tick()
    eq(ns.Paint:Brush(), 2, "still tagging while the bag is open")
    frame:Hide() -- the combined bag hides without any event
    tick()
    eq(ns.Paint:Brush(), nil, "closing the tag button's bag stops it")
end)

test("Esc stops tagging and is not passed on; other keys are", function()
    setupBags(PAINT)
    ns.Paint:Start(2)
    local keys = ns.Paint.keys
    eq(keys:IsShown(), true, "listening while tagging")
    keys.scripts.OnKeyDown(keys, "W")
    eq(keys.propagate, true, "W passes on")
    keys.scripts.OnKeyDown(keys, "ESCAPE")
    eq(keys.propagate, false, "Esc is caught")
    eq(ns.Paint:Brush(), nil, "tagging stopped")
    keys.scripts.OnKeyUp(keys, "ESCAPE")
    eq(keys.propagate, true, "keys pass on again after key up")
    eq(keys:IsShown(), false, "not listening after stopping")
end)

test("a label in the tag's colour follows the cursor while tagging", function()
    setupBags(PAINT)
    ns.Paint:Start(2)
    local label = ns.Paint.label
    eq(label:IsShown(), true, "shown while tagging")
    eq(label.Text.text, "Vendor")
    eq(label.Swatch.color, "1,0.13,0.13", "the tag's colour")
    ns.Paint:Start(Tags.REMOVE)
    eq(label.Text.text, "Clear tag")
    ns.Paint:Stop()
    eq(label:IsShown(), false, "hidden after stopping")
end)

-- ItemTagsAPI ----------------------------------------------------------------------

test("API: tags are copies, found by name in any case", function()
    _G.CreateFrame = nil
    load({ "Common", "Core", "Tags", "API" }, nil)
    local list = ItemTagsAPI.Tags()
    eq(#list, 3); eq(list[1].name, "Crafting"); eq(list[2].id, 2)
    list[1].name = "Changed"
    eq(Tags:List()[1].name, "Crafting", "a copy")
    eq(ItemTagsAPI.FindTag("vendor").name, "Vendor")
    eq(ItemTagsAPI.FindTag("nope"), nil)
end)

test("API: an item's tag, and change callbacks", function()
    _G.CreateFrame = nil
    load({ "Common", "Core", "Tags", "API" }, nil)
    local calls = 0
    ItemTagsAPI.OnChange(function() calls = calls + 1 end)
    eq(ItemTagsAPI.ItemTag(100), nil)
    Tags:SetItemTag(100, 2)
    eq(ItemTagsAPI.ItemTag(100).name, "Vendor")
    eq(ItemTagsAPI.ItemTag(100).color, "FFFF2020")
    Tags:Add("DE", "FF000000")
    eq(calls, 2)
end)

-- Disenchant button ---------------------------------------------------------------

local WEAPON, ARMOR, TRADE = 2, 4, 7
local de -- { combat, bags = { [bag] = { [slot] = { itemID, quality, class, locked } } } }
local function setupDE(bags, settings)
    de = { combat = false, bags = bags }
    _G.InCombatLockdown = function() return de.combat end
    _G.ItemLockItems = nil
    _G.C_Container = {
        GetContainerNumSlots = function(bag) return de.bags[bag] and 4 or 0 end,
        GetContainerItemInfo = function(bag, slot)
            local it = de.bags[bag] and de.bags[bag][slot]
            return it and { itemID = it[1], quality = it[2], isLocked = it[4] or false } or nil
        end,
    }
    _G.C_Item = { GetItemInfoInstant = function(id)
        for _, slots in pairs(de.bags) do
            for _, it in pairs(slots) do
                if it[1] == id then return id, nil, nil, nil, nil, it[3], 0 end
            end
        end
    end }
    _G.CreateFrame = function(_, name)
        local f = { attrs = {}, name = name }
        function f:SetAttribute(k, v) self.attrs[k] = v end
        function f:RegisterForClicks() end
        function f:RegisterEvent() end
        function f:SetScript(n, fn) if n == "OnEvent" then self.onEvent = fn end end
        function f:Hide() end
        function f:SetShown() end
        return f
    end
    load({ "Common", "Core", "Tags", "Disenchant" }, nil)
    for k, v in pairs(settings or {}) do ns.settings[k] = v end
    ns.Disenchant.Update()
end
local function target()
    local a = ns.Disenchant.button.attrs
    return a.type, a["target-bag"], a["target-slot"]
end

test("disenchant tag: a tag named DE unless one is chosen", function()
    setupDE({})
    eq(ns.Disenchant.TagID(), nil, "no DE tag yet")
    local id = Tags:Add("de", "FF000000")
    eq(ns.Disenchant.TagID(), id, "named de, any case")
    ns.settings.disenchantTag = 2
    eq(ns.Disenchant.TagID(), 2, "chosen tag wins")
    Tags:Delete(2)
    eq(ns.Disenchant.TagID(), id, "deleted choice falls back")
    ns.settings.disenchantTag = ns.Disenchant.NONE
    eq(ns.Disenchant.TagID(), nil, "None")
end)

test("disenchant targets the first suitable tagged item", function()
    setupDE({
        [0] = {
            [1] = { 100, 2, WEAPON },        -- not tagged
            [2] = { 101, 1, ARMOR },         -- tagged, white
            [3] = { 102, 2, TRADE },         -- tagged, not gear
            [4] = { 103, 2, ARMOR, true },   -- tagged, locked by the client
        },
        [2] = { [3] = { 104, 3, ARMOR }, [4] = { 105, 2, WEAPON } },
        [1] = { [4] = { 106, 2, WEAPON } },  -- tagged, ItemLock'd
    })
    local id = Tags:Add("DE", "FF000000")
    for _, item in ipairs({ 101, 102, 103, 104, 105, 106 }) do Tags:SetItemTag(item, id) end
    _G.ItemLockItems = { [106] = true }
    ns.Disenchant.Update()
    local t, bag, slot = target()
    eq(t, "spell"); eq(bag, 2); eq(slot, 3)
    eq(ns.Disenchant.button.attrs.spell, 13262)
    eq(ns.Disenchant.button.attrs.useOnKeyDown, false, "/click sends an up click")
    _G.ItemLockItems = nil
    ns.Disenchant.Update()
    t, bag, slot = target()
    eq(bag, 1, "bag 1 before bag 2 once unlocked"); eq(slot, 4)
end)

test("no target: the button does nothing", function()
    setupDE({ [0] = { [1] = { 100, 2, WEAPON } } })
    Tags:Add("DE", "FF000000")
    eq(target(), nil)
end)

test("in combat the target waits for combat to end", function()
    setupDE({ [0] = { [1] = { 100, 2, WEAPON } } })
    local id = Tags:Add("DE", "FF000000")
    de.combat = true
    Tags:SetItemTag(100, id)
    eq(target(), nil, "unchanged in combat")
    de.combat = false
    ns.fire("PLAYER_REGEN_ENABLED")
    local t, bag, slot = target()
    eq(t, "spell"); eq(bag, 0); eq(slot, 1)
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
