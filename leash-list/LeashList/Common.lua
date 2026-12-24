-- Helpers shared by every addon in this repository. Each addon embeds its own
-- copy as Common.lua, loaded first in its .toc. Edit shared/Common.lua and run
-- scripts/sync-shared.sh; never edit the copies.
--
-- The addon's Core.lua sets:
--   ns.DEFAULTS  every setting and its default, saved in <AddonName>Settings
--   ns.COLOR     the chat prefix colour as "rrggbb" (optional)
--   ns.TITLE     the name players see in chat and the options, when it isn't
--                the folder name (optional; settings stay keyed by the folder)
local ADDON, ns = ...
ns.ADDON = ADDON

function ns.IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end

-- r, g, b (0-1) from an "AARRGGBB" or "RRGGBB" hex string; nil if it isn't one.
function ns.ParseColor(hex)
    if type(hex) ~= "string" then return nil end
    hex = hex:gsub("^#", "")
    if #hex == 8 then hex = hex:sub(3) end
    if #hex ~= 6 or hex:find("[^%x]") then return nil end
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

-- The realm number from a "Player-<realm>-<hex>" GUID; nil for anything else.
function ns.RealmID(guid)
    local id = type(guid) == "string" and guid:match("^Player%-(%d+)%-")
    return id and tonumber(id) or nil
end

-- Rulesets and factions. Forever's rulesets (Normal, PvP, Roleplay, Roleplay PvP) are
-- separate worlds: players only meet players of their own ruleset. No API names the
-- ruleset; the realm number in a character's GUID follows it (docs/forever-notes.md),
-- so "<realm id>-<faction>" is the group of characters that share an auction house,
-- can mail each other, and meet the same players as friends and foes.
local myRealm
function ns.MyRealmID()
    myRealm = myRealm or ns.RealmID(UnitGUID("player"))
    return myRealm
end

-- "<realm id>-<faction>", or nil until both are known (very early after login the
-- GUID can be nil). The faction is read each time: a new Pandaren picks one later.
function ns.GroupOf(realmID, faction)
    if not realmID or type(faction) ~= "string" or faction == "" then return nil end
    return realmID .. "-" .. faction
end

function ns.Group()
    return ns.GroupOf(ns.MyRealmID(), UnitFactionGroup("player"))
end

-- Names -------------------------------------------------------------------------

-- A character's display name: "first<sep>surname", or just the first name when the
-- surname is missing or empty.
function ns.FullName(first, surname)
    if first and first ~= "" and surname and surname ~= "" then
        local sep = Constants and Constants.CharacterNameSeparatorConsts
            and Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR or " "
        return first .. sep .. surname
    end
    return first
end

-- On Forever every character has a first name and a surname, and the game only finds a
-- character by both (whispers, mail, /invite). Never name a character by UnitName alone.

-- A unit's full name ("First Last"), or nil when there is none or it is secret.
function ns.UnitFullName(unit)
    local first, surname = (UnitNameUnmodified or UnitName)(unit)
    if type(first) ~= "string" or ns.IsSecret(first) or first == "" then return nil end
    if ns.IsSecret(surname) then return nil end
    return ns.FullName(first, type(surname) == "string" and surname or nil)
end

-- The logged-in character's full name.
function ns.PlayerFullName()
    return ns.UnitFullName("player")
end

-- The full name of the player a unit menu (Menu.ModifyMenu "MENU_UNIT_*") was opened
-- on: from its unit, else its name and surname (a chat name may hold both in name).
function ns.MenuFullName(context)
    if type(context) ~= "table" then return nil end
    local unit = context.unit
    if type(unit) == "string" and not ns.IsSecret(unit) then
        local name = ns.UnitFullName(unit)
        if name then return name end
    end
    local first, surname = context.name, context.surname
    if type(first) ~= "string" or ns.IsSecret(first) or first == "" or ns.IsSecret(surname) then return nil end
    return ns.FullName(first, type(surname) == "string" and surname or nil)
end

-- Whether two full names are the same character (case-insensitive).
function ns.SameName(a, b)
    return type(a) == "string" and type(b) == "string" and a:lower() == b:lower()
end

-- Splits typed text that starts with a full name ("Ana Smith rest of it") into the name
-- and the rest; nil when it doesn't start with two words.
function ns.SplitLeadingName(text)
    local first, surname, rest = (text or ""):match("^%s*(%S+)%s+(%S+)%s*(.-)%s*$")
    if not first then return nil end
    return ns.FullName(first, surname), rest
end

-- Tooltips ---------------------------------------------------------------------

local function validTooltip(tooltip)
    return tooltip == GameTooltip or tooltip == ItemRefTooltip
        or tooltip == ShoppingTooltip1 or tooltip == ShoppingTooltip2
        or tooltip == ItemRefShoppingTooltip1 or tooltip == ItemRefShoppingTooltip2
end

-- The item link of an item tooltip being post-processed, or nil when the tooltip is
-- not one to add lines to (forbidden, not a standard item tooltip, or without
-- processing info). Some getters hand over a link without the real item (recipes
-- shown via a hyperlink, merchant items), so the link is looked up again as
-- Syndicator does. The second result is the displayed item's ID, a fallback when
-- the link is missing. The data argument is unused; the tooltip's own info is read.
function ns.TooltipItemLink(tooltip, data)
    if tooltip:IsForbidden() or not validTooltip(tooltip) then return nil end
    local info = tooltip.processingInfo
    -- Some tooltips (old-style addon scans) have no processing info.
    if not info or info.excludeLines then return nil end
    local _, link, displayedID = TooltipUtil.GetDisplayedItem(tooltip)
    local getter = info.getterName
    if getter == "GetHyperlink" then
        local _, newLink = C_Item.GetItemInfo(info.getterArgs[1])
        link = newLink or link
    elseif getter == "GetMerchantItem" then
        link = GetMerchantItemLink(info.getterArgs[1]) or link
    end
    return link, displayedID
end

-- Bag slots -------------------------------------------------------------------

-- Drawing on Blizzard's bag and bank item buttons (ItemLock, ItemTags). Callbacks run for
-- every shown item button whenever Blizzard redraws a bag frame or a bank button. Nothing
-- is hooked or registered until an addon calls OnUpdate.
local BagSlots = {}
ns.BagSlots = BagSlots
local bagCallbacks = {}
local hookedBagFrames = {}
local seenBagButtons = {} -- every button passed to a callback, in first-seen order
local seenBagButton = {}

-- The item ID in a Blizzard bag or bank item button, or nil. Bank buttons (the tabbed
-- BankPanel) know their bag and slot as bank tab and container slot.
function BagSlots.ItemID(button)
    local bag, slot
    if button.GetBankTabID then
        bag, slot = button:GetBankTabID(), button:GetContainerSlotID()
    else
        bag, slot = button:GetBagID(), button:GetID()
    end
    if not bag or not slot then return nil end
    return C_Container.GetContainerItemID(bag, slot)
end

local function visitBagButton(button)
    if not seenBagButton[button] then
        seenBagButton[button] = true
        seenBagButtons[#seenBagButtons + 1] = button
    end
    for _, fn in ipairs(bagCallbacks) do fn(button) end
end

local function updateBagFrame(frame)
    if not frame:IsShown() then return end
    for _, button in frame:EnumerateValidItems() do visitBagButton(button) end
end

-- Blizzard's bag frames (the combined bag first, shown or not), read straight from the
-- frames. Never call ContainerFrameUtil_EnumerateContainerFrames, _EnumerateBagFrames or
-- _GetShownFrameForID: they build a cached frame list on their first call, and when an
-- addon's call builds it, every bag open reads the tainted list. The bank opens the bags
-- before it picks its tab, so its bank type was then set tainted and right-clicking bag
-- items at the bank was blocked (UseContainerItem).
function BagSlots.Frames()
    local frames = {}
    if ContainerFrameCombinedBags then frames[1] = ContainerFrameCombinedBags end
    local list = ContainerFrameContainer and ContainerFrameContainer.ContainerFrames
    for _, frame in ipairs(list or {}) do frames[#frames + 1] = frame end
    return frames
end

-- The shown bag frame holding bag bagID (0 is the backpack), or nil.
function BagSlots.ShownFrameFor(bagID)
    for _, frame in ipairs(BagSlots.Frames()) do
        if frame:IsShown() and frame.MatchesBagID and frame:MatchesBagID(bagID) then return frame end
    end
end

-- Hooks bag frames not seen before, then runs every callback over every shown bag and
-- bank button.
function BagSlots.Refresh()
    for _, frame in ipairs(BagSlots.Frames()) do
        if not hookedBagFrames[frame] and frame.UpdateItems then
            hookedBagFrames[frame] = true
            hooksecurefunc(frame, "UpdateItems", updateBagFrame)
        end
        updateBagFrame(frame)
    end
    if BankPanel and BankPanel.EnumerateValidItems and BankPanel:IsShown() then
        for button in BankPanel:EnumerateValidItems() do visitBagButton(button) end
    end
end

-- fn(button) runs for each shown bag or bank item button on every redraw and Refresh.
function BagSlots.OnUpdate(fn)
    if #bagCallbacks == 0 then
        if EventRegistry then
            EventRegistry:RegisterCallback("ContainerFrame.OpenBag", BagSlots.Refresh, BagSlots)
            EventRegistry:RegisterCallback("ContainerFrame.OpenAllBags", BagSlots.Refresh, BagSlots)
        end
        ns.On("BAG_UPDATE_DELAYED", BagSlots.Refresh)
        -- Every bank button's redraw goes through this (Forever's bank button mixin calls
        -- it by name), so hooking the mixin covers buttons made later.
        if BankPanelItemButtonMixin and BankPanelItemButtonMixin.Refresh then
            hooksecurefunc(BankPanelItemButtonMixin, "Refresh", visitBagButton)
        end
    end
    bagCallbacks[#bagCallbacks + 1] = fn
end

-- fn(button) for every button a callback has seen, shown or not.
function BagSlots.Each(fn)
    for _, button in ipairs(seenBagButtons) do fn(button) end
end

-- Tooltip modifier key ---------------------------------------------------------

-- Choices for an addon's "only while a key is held" option, for Options:Dropdown.
ns.MODIFIER_CHOICES = {
    { "none", "Always" },
    { "alt", "Only while Alt is held" },
    { "ctrl", "Only while Ctrl is held" },
    { "shift", "Only while Shift is held" },
}

local MODIFIERS = {
    alt = { held = function() return IsAltKeyDown() end, label = "Alt", keys = { LALT = true, RALT = true } },
    ctrl = { held = function() return IsControlKeyDown() end, label = "Ctrl", keys = { LCTRL = true, RCTRL = true } },
    shift = { held = function() return IsShiftKeyDown() end, label = "Shift", keys = { LSHIFT = true, RSHIFT = true } },
}

-- Whether tooltip lines gated on `which` ("none", "alt", "ctrl", "shift") may show now.
function ns.ModifierHeld(which)
    local m = MODIFIERS[which]
    return not m or m.held()
end

-- Adds "Hold Alt for details" to a tooltip, once per tooltip and key even when several
-- addons ask (each addon has its own copy of this file, so the record is a global).
-- A tooltip's processingInfo is new each time it is built.
ForeverTooltipHints = ForeverTooltipHints or setmetatable({}, { __mode = "k" })
function ns.AddModifierHint(tooltip, which)
    local m = MODIFIERS[which]
    local info = tooltip.processingInfo
    if not m or not info then return end
    local shown = ForeverTooltipHints[info]
    if not shown then
        shown = {}
        ForeverTooltipHints[info] = shown
    end
    if shown[which] then return end
    shown[which] = true
    tooltip:AddLine(("Hold %s for details"):format(m.label), 0.5, 0.5, 0.5)
end

-- Rebuilds the shown tooltips when the key named by getWhich() goes down or up, so the
-- gated lines appear and disappear: the hover tooltip and the one a chat link opens.
-- Rebuilt on the next frame, so several addons asking at once cause a single rebuild.
function ns.RefreshTooltipOnModifier(getWhich)
    ns.On("MODIFIER_STATE_CHANGED", function(key)
        local m = MODIFIERS[getWhich()]
        if not (m and m.keys[key]) then return end
        for _, tooltip in ipairs({ GameTooltip, ItemRefTooltip }) do
            if tooltip and tooltip:IsShown() and tooltip.RefreshDataNextUpdate then
                tooltip:RefreshDataNextUpdate()
            end
        end
    end)
end

-- Recipes ---------------------------------------------------------------------

-- Required, non-zero reagent slots of a C_TradeSkillUI.GetRecipeSchematic result, as
-- { {itemIDs = {...}, qty = n}, ... }. Slots without any item ID are kept (itemIDs = {}).
function ns.RecipeSlots(schematic)
    local slots = {}
    for _, slot in ipairs(schematic and schematic.reagentSlotSchematics or {}) do
        if slot.required and slot.quantityRequired > 0 then
            local itemIDs = {}
            for _, reagent in ipairs(slot.reagents) do
                if reagent.itemID then itemIDs[#itemIDs + 1] = reagent.itemID end
            end
            -- Kept even with no item IDs (e.g. a currency reagent), so callers treat it as
            -- unowned and unpriced rather than silently dropping a requirement.
            slots[#slots + 1] = { itemIDs = itemIDs, qty = slot.quantityRequired }
        end
    end
    return slots
end

-- Search ----------------------------------------------------------------------

-- Tiers, best first. Within-tier refinement stays below 1 so it never crosses a tier.
local EXACT, PREFIX, WORD_START, SUBSTRING, SUBSEQUENCE = 5, 4, 3, 2, 1

local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Position of the first match of q at the start of a word after the first, or nil.
local function wordStart(name, q)
    local from = 2
    while true do
        local i = name:find(q, from, true)
        if not i then return nil end
        if i > 1 and not name:sub(i - 1, i - 1):match("%w") then return i end
        from = i + 1
    end
end

-- How well query matches name: higher is better, nil means no match. Case-insensitive.
-- Tiers: exact > prefix > word start > substring > subsequence (tighter span first).
function ns.FuzzyScore(query, name)
    local q, n = trim(query):lower(), name:lower()
    if q == "" then return nil end
    if n == q then return EXACT end
    if n:sub(1, #q) == q then return PREFIX end
    if wordStart(n, q) then return WORD_START end
    if n:find(q, 1, true) then return SUBSTRING end
    local pos, first = 0, nil
    for i = 1, #q do
        pos = n:find(q:sub(i, i), pos + 1, true)
        if not pos then return nil end
        first = first or pos
    end
    return SUBSEQUENCE + 0.5 / (pos - first + 1)
end

-- Item keys -------------------------------------------------------------------

-- "<itemID>", or "<itemID>:<suffix>" for random-suffix items, so "of the Eagle" and
-- "of the Bear" variants stay apart (AuctionValue prices by these keys).
function ns.ItemKey(itemID, suffix)
    if suffix and suffix ~= 0 then return itemID .. ":" .. suffix end
    return tostring(itemID)
end

-- The item key of a link or item string: item:<id>:<enchant>:<g1>:<g2>:<g3>:<g4>:<suffix>;
-- empty fields count as 0. nil for anything else.
function ns.ItemKeyFromLink(link)
    if type(link) ~= "string" then return nil end
    local body = link:match("item:([%-%d:]*)")
    if not body or body == "" then return nil end
    local fields = {}
    for field in (body .. ":"):gmatch("([^:]*):") do
        fields[#fields + 1] = tonumber(field) or 0
    end
    local id = fields[1]
    if not id or id == 0 then return nil end
    return ns.ItemKey(id, fields[7] or 0)
end

-- Chat ------------------------------------------------------------------------

function ns.Print(msg)
    print(("|cff%s%s:|r %s"):format(ns.COLOR or "7fbfff", ns.TITLE or ADDON, msg))
end

-- Printed only while the addon's `debug` setting is on.
function ns.Debug(msg)
    if ns.settings and ns.settings.debug then ns.Print("|cff999999" .. msg .. "|r") end
end

function ns.OnOff(v)
    return v and "|cff7fd47fon|r" or "|cffff5050off|r"
end

-- The slash command help: a heading, then one indented line per command.
function ns.PrintHelp(lines)
    ns.Print("commands:")
    for _, line in ipairs(lines) do print("  " .. line) end
end

-- Nameplates ------------------------------------------------------------------

-- Helpers for addons that restyle nameplate unit frames (PartyPlates,
-- KillOnSight). Unit frames are pooled, so whoever styles one must Restore it.
local PlateKit = {}
ns.PlateKit = PlateKit

local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
local STRATA_INDEX = {}
for i, s in ipairs(STRATA) do STRATA_INDEX[s] = i end

-- The strata one above `strata` (the same if it's already the top one).
function PlateKit.Above(strata)
    for i, s in ipairs(STRATA) do
        if s == strata then return STRATA[math.min(i + 1, #STRATA)] end
    end
    return strata
end

-- Whether `frame` is a (non-forbidden) nameplate unit frame.
function PlateKit.IsUnitFrame(frame)
    return frame and not frame:IsForbidden() and type(frame.unit) == "string"
        and frame.unit:find("^nameplate") ~= nil and frame.healthBar ~= nil
end

-- The unit frame of a nameplate unit's plate; nil for forbidden plates.
function PlateKit.FrameForUnit(unit)
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    return plate and plate.UnitFrame
end

-- The highest strata any shown plate (or its unit frame, unless it's raised by
-- any addon using PlateKit, or isOurs says it's one of ours) is in.
local function topStrata(isOurs)
    local top = "BACKGROUND"
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        local candidates = { plate:GetFrameStrata() }
        local f = plate.UnitFrame
        if f and not f.plateKitRaised and not (isOurs and isOurs(f)) then
            candidates[2] = plate.UnitFrame:GetFrameStrata()
        end
        for _, s in ipairs(candidates) do
            if (STRATA_INDEX[s] or 0) > STRATA_INDEX[top] then top = s end
        end
    end
    return top
end

-- Frames currently fitted: the plate's OnSizeChanged hook resizes them.
local fitted = setmetatable({}, { __mode = "k" })
local resizeHooked = setmetatable({}, { __mode = "k" })

-- The unit frame normally fills its plate (SetAllPoints), so scaling it would
-- keep the width and only grow the height. Fitted, it is anchored at the
-- plate's bottom with the plate's size, then scaled: it grows evenly in both
-- directions, upwards from the plate's bottom edge.
function PlateKit.Fit(frame, scale)
    local base = frame:GetParent()
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOM", base, "BOTTOM")
    frame:SetSize(base:GetSize())
    frame:SetScale(scale)
    fitted[frame] = true
    if not resizeHooked[base] then
        resizeHooked[base] = true
        base:HookScript("OnSizeChanged", function(self)
            local f = self.UnitFrame
            if f and fitted[f] then f:SetSize(self:GetSize()) end
        end)
    end
end

-- One strata above the highest any plate is in (the game may put enemy plates
-- higher than friendly ones), so the frame draws over every other plate.
-- Raised frames are marked on the frame itself and left out of that scan, so
-- two addons embedding PlateKit (each with its own copy) don't leapfrog each
-- other up to TOOLTIP. isOurs(unitFrame) -> bool also leaves frames out.
function PlateKit.Raise(frame, isOurs)
    frame:SetFrameStrata(PlateKit.Above(topStrata(isOurs)))
    frame.plateKitRaised = true
end

-- Back to the game's layout: scale 1, filling the plate, the plate's strata.
function PlateKit.Restore(frame)
    local base = frame:GetParent()
    fitted[frame] = nil
    frame.plateKitRaised = nil
    frame:SetScale(1)
    frame:ClearAllPoints()
    frame:SetAllPoints(base)
    frame:SetFrameStrata(base:GetFrameStrata())
end

-- An edge border `size` thick around `parent`, above its contents.
function PlateKit.Border(parent, size)
    local border = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    border:SetPoint("TOPLEFT", -size, size)
    border:SetPoint("BOTTOMRIGHT", size, -size)
    border:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = size })
    border:SetFrameLevel(parent:GetFrameLevel() + 5)
    return border
end

-- Events ----------------------------------------------------------------------

-- Tiny event bus: modules call ns.On(event, fn); fn gets the event's arguments.
local handlers = {}
local frame = CreateFrame("Frame")

function ns.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        frame:RegisterEvent(event)
    end
    table.insert(handlers[event], fn)
end

-- Each handler runs on its own: one that errors is reported (as the game reports any
-- error) and the rest still run.
frame:SetScript("OnEvent", function(_, event, ...)
    local report = geterrorhandler and geterrorhandler() or print
    for _, fn in ipairs(handlers[event]) do xpcall(fn, report, ...) end
end)

-- Item names ------------------------------------------------------------------

-- On Forever most item names aren't in the client's files: they load from the server
-- when asked for. An item with a base record but no name record (unreleased items,
-- e.g. Season of Discovery recipe outputs) is answered with a failure every time, and
-- an ID with no record at all is never answered.
--
-- ns.ItemName(itemID, onLoaded): the item's name, or nil while it isn't loaded. A
-- missing name is requested (again only after ITEM_RETRY seconds without an answer, or
-- once loaded data was evicted). When it arrives, onLoaded(itemIDs) is called on the
-- next frame, once per function however many arrived: itemIDs lists them. An item
-- the client can't name is not asked for again this session and never calls back.
local ITEM_RETRY = 10
local itemAsked = {}   -- itemID -> GetTime() of the last request still unanswered
local itemDead = {}    -- itemID -> true: the client can't name it
local itemWaiting = {} -- itemID -> { [fn] = true }
local itemReady = {}   -- fn -> { itemID, ... } to call back on the next frame
local itemFlushing, itemListening = false, false

local function itemFlush()
    itemFlushing = false
    local ready = itemReady
    itemReady = {}
    local report = geterrorhandler and geterrorhandler() or print
    for fn, ids in pairs(ready) do xpcall(fn, report, ids) end
end

local function knownName(itemID)
    local name = C_Item.GetItemNameByID(itemID)
    if name and name ~= "" then return name end
end

local function itemArrived(itemID, success)
    if ns.IsSecret(itemID) or ns.IsSecret(success) then return end
    if not (itemAsked[itemID] or itemWaiting[itemID]) then return end
    if knownName(itemID) then
        for fn in pairs(itemWaiting[itemID] or {}) do
            local ids = itemReady[fn] or {}
            itemReady[fn] = ids
            ids[#ids + 1] = itemID
        end
        itemAsked[itemID], itemWaiting[itemID] = nil, nil
        if not itemFlushing and next(itemReady) then
            itemFlushing = true
            C_Timer.After(0, itemFlush)
        end
    elseif success == false then
        itemDead[itemID], itemAsked[itemID], itemWaiting[itemID] = true, nil, nil
    end
end

function ns.ItemName(itemID, onLoaded)
    if not itemID then return nil end
    local name = knownName(itemID)
    if name or itemDead[itemID] then return name end
    if not C_Item.GetItemInfoInstant(itemID) then -- no such item on this client
        itemDead[itemID] = true
        return nil
    end
    if not itemListening then
        itemListening = true
        ns.On("ITEM_DATA_LOAD_RESULT", itemArrived)
        ns.On("GET_ITEM_INFO_RECEIVED", itemArrived)
    end
    if onLoaded then
        itemWaiting[itemID] = itemWaiting[itemID] or {}
        itemWaiting[itemID][onLoaded] = true
    end
    local now = GetTime()
    if not itemAsked[itemID] or now - itemAsked[itemID] >= ITEM_RETRY then
        itemAsked[itemID] = now
        C_Item.RequestLoadItemDataByID(itemID)
    end
    return nil
end

-- "just now", "5 minutes ago", "an hour ago", "yesterday", "3 weeks ago", "2 years ago".
-- short, for tight spots such as a tooltip's brackets: "now", "5m", "1h", "2d", "3w",
-- "4mo", "2y".
local SPANS = {
    { 60, "minute", "m" }, { 3600, "hour", "h" }, { 86400, "day", "d" },
    { 7 * 86400, "week", "w" }, { 30 * 86400, "month", "mo" }, { 365 * 86400, "year", "y" },
}

function ns.Ago(seconds, short)
    seconds = math.max(0, seconds or 0)
    if seconds < 60 then return short and "now" or "just now" end
    local span = SPANS[1]
    for _, s in ipairs(SPANS) do
        if seconds >= s[1] then span = s end
    end
    local n = math.floor(seconds / span[1])
    if short then return n .. span[3] end
    if n == 1 then
        if span[2] == "day" then return "yesterday" end
        return (span[2] == "hour" and "an " or "a ") .. span[2] .. " ago"
    end
    return n .. " " .. span[2] .. "s ago"
end

-- Settings --------------------------------------------------------------------

local onLoaded = {}

-- fn runs once the addon's saved variables are loaded and ns.settings is
-- ready, in the order registered (Core.lua's first).
function ns.OnLoaded(fn)
    table.insert(onLoaded, fn)
end

-- Settings from older versions are dropped; missing ones get their default.
function ns.MergeSettings(saved, defaults)
    for k in pairs(saved) do
        if defaults[k] == nil then saved[k] = nil end
    end
    for k, v in pairs(defaults) do
        if saved[k] == nil then saved[k] = v end
    end
    return saved
end

ns.On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    local global = ADDON .. "Settings"
    if _G[global] and ns.MigrateSettings then ns.MigrateSettings(_G[global]) end
    _G[global] = ns.MergeSettings(_G[global] or {}, ns.DEFAULTS or {})
    ns.settings = _G[global]
    for _, fn in ipairs(onLoaded) do fn() end
end)

-- Options window --------------------------------------------------------------

-- Builds Esc > Options > AddOns > <AddonName>. Controls read and write
-- ns.settings directly, so slash commands and the window always agree. Call
-- Begin, add controls, then End, from an ns.OnLoaded callback. Button is a row
-- with no setting: onClick runs when its button is pressed.
local Options = {}
ns.Options = Options

local VAR_TYPES = { boolean = "Boolean", number = "Number", string = "String" }

-- The registered setting for a key in ns.DEFAULTS; its type follows the default.
local function register(key, label, onChange)
    local default = ns.DEFAULTS[key]
    local setting = Settings.RegisterAddOnSetting(Options.category, (ADDON .. "_" .. key):upper(), key,
        ns.settings, Settings.VarType[VAR_TYPES[type(default)]], label, default)
    if onChange then setting:SetValueChangedCallback(function() onChange() end) end
    return setting
end

function Options:Begin()
    self.category, self.layout = Settings.RegisterVerticalLayoutCategory(ns.TITLE or ADDON)
end

function Options:End()
    Settings.RegisterAddOnCategory(self.category)
end

function Options:Header(text)
    self.layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
end

function Options:Checkbox(key, label, tooltip, onChange)
    Settings.CreateCheckbox(self.category, register(key, label, onChange), tooltip)
end

-- format(value) -> the label shown right of the slider. Returns the setting, whose
-- SetValue also moves the slider (for typing an exact value, say).
function Options:Slider(key, label, tooltip, min, max, step, format, onChange)
    local options = Settings.CreateSliderOptions(min, max, step)
    options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, format)
    local setting = register(key, label, onChange)
    Settings.CreateSlider(self.category, setting, options, tooltip)
    return setting
end

-- choices: list of { value, label }, or a function returning one (read each time
-- the list opens).
function Options:Dropdown(key, label, choices, tooltip, onChange)
    Settings.CreateDropdown(self.category, register(key, label, onChange), function()
        local container = Settings.CreateControlTextContainer()
        local list = type(choices) == "function" and choices() or choices
        for _, c in ipairs(list) do container:Add(c[1], c[2]) end
        return container:GetData()
    end, tooltip)
end

-- The colour is stored as an "AARRGGBB" hex string.
function Options:ColorSwatch(key, label, tooltip, onChange)
    Settings.CreateColorSwatch(self.category, register(key, label, onChange), tooltip)
end

function Options:Button(label, buttonText, onClick, tooltip)
    self.layout:AddInitializer(CreateSettingsButtonInitializer(label, buttonText, onClick, tooltip, true))
end

function Options:Open()
    if self.category then Settings.OpenToCategory(self.category:GetID()) end
end

-- Minimap button ----------------------------------------------------------------

-- A round button on the minimap's edge: click runs onClick, right-click opens the
-- options, dragging moves it around the edge. ns.DEFAULTS must hold showMinimap
-- (true) and minimapAngle (degrees, 0 = right, counter-clockwise).
local MinimapButton = {}
ns.MinimapButton = MinimapButton

local mmButton, mmOpts

local function mmPlace()
    local angle = math.rad(ns.settings.minimapAngle)
    local radius = Minimap:GetWidth() / 2 + 10
    mmButton:ClearAllPoints()
    mmButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function mmDrag()
    local cx, cy = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local x, y = GetCursorPosition()
    ns.settings.minimapAngle = math.deg(math.atan2(y / scale - cy, x / scale - cx)) % 360
    mmPlace()
end

local function mmCreate()
    local b = CreateFrame("Button", ADDON .. "MinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    -- Dark disc behind the icon, so the ring never shows the map through it.
    local background = b:CreateTexture(nil, "BACKGROUND")
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetSize(24, 24)
    background:SetPoint("CENTER")

    -- A spell or item icon is cut to a circle, its baked-in square frame trimmed
    -- first; a plain texture (already round, e.g. a map pin) is drawn whole.
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(19, 19)
    icon:SetPoint("CENTER")
    if not mmOpts.plain then
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local mask = b:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask",
            "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(icon)
        icon:AddMaskTexture(mask)
    end
    b.icon = icon

    -- The ring sits in the top-left of its texture: at 50x50 from TOPLEFT its
    -- centre lands on the button's centre.
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(50, 50)
    border:SetPoint("TOPLEFT")

    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnClick", function(_, mouse)
        GameTooltip:Hide()
        if mouse == "RightButton" then Options:Open() else mmOpts.onClick() end
    end)
    b:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate", mmDrag)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(ns.TITLE or ADDON)
        GameTooltip:AddLine("Click: " .. mmOpts.click, 1, 1, 1, true)
        GameTooltip:AddLine("Right-click: options", 1, 1, 1, true)
        GameTooltip:AddLine("Drag: move", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    mmButton = b
end

-- opts: icon (texture path, or a function returning one, read whenever the button
-- is refreshed and on entering the world, e.g. to follow the player's faction),
-- plain (true: draw the icon whole, not cut round), click (what a click does, for
-- the tooltip, e.g. "show or hide the notes") and onClick. Call once while the
-- addon loads.
function MinimapButton.Setup(opts)
    mmOpts = opts
    ns.OnLoaded(MinimapButton.Refresh)
    ns.On("PLAYER_ENTERING_WORLD", function()
        if ns.settings then MinimapButton.Refresh() end
    end)
end

-- Shows or hides the button per the showMinimap setting.
function MinimapButton.Refresh()
    if not ns.settings.showMinimap then
        if mmButton then
            mmButton:SetScript("OnUpdate", nil)
            mmButton:Hide()
        end
        return
    end
    if not mmButton then mmCreate() end
    local icon = mmOpts.icon
    if type(icon) == "function" then icon = icon() end
    mmButton.icon:SetTexture(icon)
    mmPlace()
    mmButton:Show()
end

-- Adds the "Show minimap button" checkbox to the options window being built.
function MinimapButton.Checkbox(o)
    o:Checkbox("showMinimap", "Show minimap button",
        ("Show the %s button on the minimap. Click it to %s; right-click for these options; drag it to move it.")
            :format(ns.TITLE or ADDON, mmOpts.click), MinimapButton.Refresh)
end

-- Tag settings ------------------------------------------------------------------
-- A setting naming one of ItemTags' tags (through its global ItemTagsAPI, so ItemTags
-- isn't needed): AUTO means the tag with a given name, NONE no tag, anything else a tag
-- ID. A chosen tag that was deleted falls back to AUTO.
local TagSetting = { AUTO = 0, NONE = -1 }
ns.TagSetting = TagSetting

function TagSetting.Available()
    return type(ItemTagsAPI) == "table" and type(ItemTagsAPI.FindTag) == "function"
end

-- The tag ID the setting value means, or nil.
function TagSetting.Resolve(value, defaultName)
    if value == TagSetting.NONE or not TagSetting.Available() then return nil end
    if value ~= TagSetting.AUTO then
        for _, t in ipairs(ItemTagsAPI.Tags()) do
            if t.id == value then return t.id end
        end
    end
    local t = ItemTagsAPI.FindTag(defaultName)
    return t and t.id or nil
end

-- The item's tag ID, or nil.
function TagSetting.ItemTagID(itemID)
    if not TagSetting.Available() then return nil end
    local t = ItemTagsAPI.ItemTag(itemID)
    return t and t.id or nil
end

-- Choices for Options:Dropdown: automatic, every tag, then none.
function TagSetting.Choices(defaultName)
    local out = { { TagSetting.AUTO, ('Automatic (a tag named "%s")'):format(defaultName) } }
    if TagSetting.Available() then
        for _, t in ipairs(ItemTagsAPI.Tags()) do out[#out + 1] = { t.id, t.name } end
    end
    out[#out + 1] = { TagSetting.NONE, "None" }
    return out
end

-- Money ------------------------------------------------------------------------

-- Money as the game shows it: coin icons, thousands separated, rounded to whole
-- copper; a grey "?" for nil (a price that isn't known). hideCopper leaves the copper
-- off large amounts (GetMoneyString's gold threshold).
function ns.MoneyText(copper, hideCopper)
    if copper == nil then return "|cff808080?|r" end
    return GetMoneyString(math.floor(copper + 0.5), true, hideCopper)
end

-- A gain or loss of money: green with a "+" for a gain, red with a "-" for a loss (the
-- coin icons keep their own colours), plain for none, grey "?" for nil.
function ns.GainText(copper, hideCopper)
    if copper == nil then return ns.MoneyText(nil) end
    if copper > 0 then return "|cff40ff40+" .. ns.MoneyText(copper, hideCopper) .. "|r" end
    if copper < 0 then return "|cffff4040-" .. ns.MoneyText(-copper, hideCopper) .. "|r" end
    return ns.MoneyText(0, hideCopper)
end

-- Copper from typed money such as "1g 50s", "75s", "20c" or "2g5s"; a number alone is
-- silver. nil when it can't be read.
function ns.ParseMoney(text)
    text = (text or ""):lower():gsub("%s+", "")
    if text == "" then return nil end
    if text:match("^%d+%.?%d*$") then return math.floor(tonumber(text) * 100 + 0.5) end
    local total = 0
    local rest = text:gsub("(%d+%.?%d*)([gsc])", function(n, unit)
        total = total + tonumber(n) * ({ g = 10000, s = 100, c = 1 })[unit]
        return ""
    end)
    if rest ~= "" then return nil end
    return math.floor(total + 0.5)
end

-- Copper as typed money that ParseMoney reads back, e.g. "1g 50s", "20c" or "0c": the
-- starting text of a box where money is typed.
function ns.TypedMoney(copper)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end

-- Prices -----------------------------------------------------------------------

-- How addons value items: what one sells for, what one costs to buy. Auction prices
-- come from AuctionValue's global AuctionValueAPI when that addon is loaded; without
-- it only vendor prices exist. A "missing" price is nil or not a number; a vendor
-- price of 0 (unsellable) counts as missing too.
local Price = {}
ns.Price = Price

Price.SELL_SOURCES = {
    { "vendor", "Vendor" },
    { "curLow", "Now low" }, { "curMed", "Now median" }, { "curHigh", "Now high" },
    { "weekLow", "7d low" }, { "weekMed", "7d median" }, { "weekHigh", "7d high" },
}
Price.BUY_SOURCES = {
    { "listings", "Listings" },
    { "curLow", "Now low" }, { "curMed", "Now median" }, { "curHigh", "Now high" },
    { "weekLow", "7d low" }, { "weekMed", "7d median" }, { "weekHigh", "7d high" },
}
Price.AH_CUT = 0.95

local WEEK_FALLBACK = { weekLow = "curLow", weekMed = "curMed", weekHigh = "curHigh" }
local LISTING_REST = "curHigh" -- what units beyond the listed ones cost

local function number(v) return type(v) == "number" and v or nil end
local function copper(v) return type(v) == "number" and v > 0 and v or nil end

-- The AH price for a field (ah(field) -> copper or nil); a 7-day field with no price
-- falls back to the same field now.
local function ahPrice(ah, field)
    if not ah then return nil end
    local v = number(ah(field))
    if v == nil and WEEK_FALLBACK[field] then v = number(ah(WEEK_FALLBACK[field])) end
    return v
end

-- Pure. Copper and "vendor" | "ah" for selling one item, or nil. vendor: what a
-- merchant pays; ah(field): AH price. A source with no AH price uses the vendor price.
-- With vendorWhenHigher the vendor wins when it beats the (cut) AH price; a tie is AH.
function Price.PickSell(source, vendorWhenHigher, ahCut, vendor, ah)
    vendor = copper(vendor)
    if source == "vendor" then
        if vendor then return vendor, "vendor" end
        return nil
    end
    local a = ahPrice(ah, source)
    if not a then
        if vendor then return vendor, "vendor" end
        return nil
    end
    if ahCut then a = math.floor(a * Price.AH_CUT) end
    if vendorWhenHigher and vendor and vendor > a then return vendor, "vendor" end
    return a, "ah"
end

-- Pure. Copper to buy one item at an AH source (not "listings"), the vendor price
-- when that is cheaper, or nil.
function Price.PickBuy(source, vendor, ah)
    vendor = copper(vendor)
    local a = ahPrice(ah, source)
    if a and vendor and vendor < a then return vendor end
    return a or vendor
end

-- Copper per unit for buying n from the listings: `cost` buys the cheapest `available`
-- (the ladder walk, nil without a ladder), what is short costs `rest` each, and a vendor
-- price below that is used instead. nil when nothing prices it. Pure.
function Price.ListingUnit(n, cost, available, rest, vendor)
    local unit
    if type(cost) == "number" and type(available) == "number" and available > 0 then
        local short = math.max(0, n - available)
        local extra = rest or cost / available
        unit = (cost + short * extra) / math.max(n, 1)
    else
        unit = rest
    end
    if vendor and (not unit or vendor < unit) then unit = vendor end
    return unit
end

local function itemID(item)
    return tonumber(tostring(item):match("^(%d+)"))
end

local function api()
    return type(AuctionValueAPI) == "table" and AuctionValueAPI or nil
end

local function ahGetter(item)
    local a = api()
    if not a or type(a.Price) ~= "function" then return nil end
    return function(field)
        local ok, v = pcall(a.Price, item, field)
        return ok and v or nil
    end
end

local vendorSell = {}

-- What a merchant pays for an item id (copper), nil when unknown or 0. Known prices
-- are cached for the session.
function Price.VendorSell(id)
    if vendorSell[id] then return vendorSell[id] end
    local ok, price = pcall(function() return select(11, C_Item.GetItemInfo(id)) end)
    price = ok and copper(price) or nil
    vendorSell[id] = price
    return price
end

-- What one item sells for under settings (sellSource, vendorWhenHigher, ahCut):
-- copper and "vendor" | "ah", or nil. vendor overrides the merchant price lookup.
function Price.Sell(item, settings, vendor)
    if vendor == nil then
        local id = itemID(item)
        vendor = id and Price.VendorSell(id) or nil
    end
    return Price.PickSell(settings.sellSource, settings.vendorWhenHigher, settings.ahCut, vendor, ahGetter(item))
end

-- Copper per unit for buying n (default 1) of an item from a BUY_SOURCES value, or nil.
-- Needs AuctionValueAPI.
function Price.Buy(item, source, n)
    local a = api()
    if not a then return nil end
    local ok, vendor = true, nil
    if type(a.VendorBuy) == "function" then ok, vendor = pcall(a.VendorBuy, item) end
    vendor = ok and copper(vendor) or nil
    local ah = ahGetter(item)
    if source ~= "listings" then return Price.PickBuy(source, vendor, ah) end
    n = math.max(1, math.ceil(n or 1))
    local cost, available
    if type(a.CostFor) == "function" then
        local okc, c, av = pcall(a.CostFor, item, n)
        if okc then cost, available = c, av end
    end
    return Price.ListingUnit(n, cost, available, ah and number(ah(LISTING_REST)), vendor)
end

-- Whether value is one of the { value, label } choices in list.
function Price.Valid(list, value)
    for _, c in ipairs(list) do
        if c[1] == value then return true end
    end
    return false
end

-- The sell settings (needs sellSource, vendorWhenHigher, ahCut in ns.DEFAULTS).
function Price.SellOptions(o, onChange)
    o:Dropdown("sellSource", "Sell price", Price.SELL_SOURCES,
        "What an item is worth when you sell it. Now: the latest scan. 7d: the 7-day average; without one, the same price now. High is what three quarters of the listed quantity sells at or below.", onChange)
    o:Checkbox("vendorWhenHigher", "Use vendor when higher",
        "Use what a merchant pays when that is more than the auction price.", onChange)
    o:Checkbox("ahCut", "Take off the AH cut",
        "Count auction prices after the auction house's 5% cut.", onChange)
end

-- The buy setting (needs buySource in ns.DEFAULTS).
function Price.BuyOptions(o, onChange)
    o:Dropdown("buySource", "Buy price", Price.BUY_SOURCES,
        "What buying an item costs (a vendor price is used when cheaper). Listings: buying the amount needed from the latest scan's listings, cheapest first; more than are listed cost Now high. Listings needs AuctionValue's Keep price ladders; without it everything costs Now high.", onChange)
end

-- Windows ------------------------------------------------------------------------

-- The standard addon window: Blizzard's ButtonFrameTemplate (a title bar, a close
-- button and an Inset) without its portrait or button bar, kept on screen, dragged by
-- its title and closed with Esc. It comes back hidden, with no OnShow/OnHide scripts:
-- set those once everything they use exists. Every window comes to the front when
-- it opens or is clicked, so two open windows never show through each other.
--   opts.name       global frame name; Esc closes the window only when it has one
--   opts.title      defaults to the addon's name
--   opts.width, opts.height
--   opts.strata     default "HIGH"
--   opts.portrait   keep the portrait
--   opts.save       remembers where it was dragged as <save>Point, <save>X and <save>Y
--                   in opts.saveIn (default ns.settings), e.g. "window"; nil: always
--                   opens centred. In ns.settings, ns.DEFAULTS must hold those keys
--                   ("CENTER", 0, 0) or they're dropped when the game loads.
--   opts.resizable  { minWidth, minHeight }: a resize grip at the bottom right; with
--                   opts.save the size is kept too, as <save>Width and <save>Height
--   opts.onSaved    runs after the position or size is saved
function ns.NewWindow(opts)
    local f = CreateFrame("Frame", opts.name, UIParent, "ButtonFrameTemplate")
    if not opts.portrait then ButtonFrameTemplate_HidePortrait(f) end
    ButtonFrameTemplate_HideButtonBar(f)
    f:SetTitle(opts.title or ns.TITLE or ADDON)
    local saved = opts.save and (opts.saveIn or ns.settings)
    local key = opts.save
    local w, h = opts.width, opts.height
    if saved and opts.resizable then
        w, h = saved[key .. "Width"] or w, saved[key .. "Height"] or h
    end
    if w and h then f:SetSize(w, h) end
    local point = saved and saved[key .. "Point"]
    if point then
        f:SetPoint(point, UIParent, point, saved[key .. "X"] or 0, saved[key .. "Y"] or 0)
    else
        f:SetPoint("CENTER")
    end
    f:SetFrameStrata(opts.strata or "HIGH")
    f:SetToplevel(true) -- clicking it brings it to the front
    -- Opening it brings it to the front too. A child gets OnShow whenever the window
    -- shows, and the addon's own OnShow, set later, doesn't replace it.
    local raiser = CreateFrame("Frame", nil, f)
    raiser:SetScript("OnShow", function() f:Raise() end)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")

    local function save()
        if saved then
            local p, _, _, x, y = f:GetPoint()
            saved[key .. "Point"], saved[key .. "X"], saved[key .. "Y"] = p, x, y
            if opts.resizable then saved[key .. "Width"], saved[key .. "Height"] = f:GetSize() end
        end
        if opts.onSaved then opts.onSaved() end
    end
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        save()
    end)
    if opts.resizable then
        local minW, minH = opts.resizable[1], opts.resizable[2]
        f:SetResizable(true)
        f:SetResizeBounds(minW, minH)
        f.ResizeGrip = CreateFrame("Button", nil, f, "PanelResizeButtonTemplate")
        f.ResizeGrip:SetPoint("BOTTOMRIGHT", -4, 4)
        f.ResizeGrip:SetFrameLevel(f:GetFrameLevel() + 10) -- over what the window adds later
        f.ResizeGrip:Init(f, minW, minH)
        f.ResizeGrip.resizeStoppedCallback = save
    end
    f:Hide()
    if opts.name then table.insert(UISpecialFrames, opts.name) end
    return f
end

-- Item requests between your characters: addons register what each character must keep
-- and what it should mail to another (CraftPlanner's craft queue, AuctionValue's owned
-- shopping lists); MailStash reads the merged result. One registry for every embedded copy,
-- in the global ForeverItemRequests. Sources are asked in `order`, lowest first, so a later
-- one can leave alone what earlier ones claimed (ClaimedBefore).
--   fn() -> { keep = { [guid] = { [itemID] = { count, reason } } },
--             sends = { { from, to, toName, itemID, count, reason, claim } } }  (GUIDs)
-- claim (optional, default count): how much of the row comes from stock the sender holds
-- now, when part of it is still to be crafted.
ns.Requests = {}
do
    local R = rawget(_G, "ForeverItemRequests")
    if not R then
        R = { sources = {}, listeners = {}, changed = {}, pending = false }
        _G.ForeverItemRequests = R
    end

    local function report(err)
        local handler = geterrorhandler and geterrorhandler()
        if handler then handler(err) end
    end

    local function result(s)
        if not s.cache then
            local ok, res = pcall(s.fn)
            if not ok then report(res); res = nil end
            s.cache = type(res) == "table" and res or {}
        end
        return s.cache
    end

    -- Marks a source stale; listeners run once on the next frame with { [name] = true }
    -- for every source changed since.
    function ns.Requests.Changed(name)
        for _, s in ipairs(R.sources) do
            if s.name == name then s.cache = nil end
        end
        R.changed[name] = true
        if R.pending then return end
        R.pending = true
        C_Timer.After(0, function()
            R.pending = false
            local changed = R.changed
            R.changed = {}
            for _, fn in ipairs(R.listeners) do xpcall(function() fn(changed) end, report) end
        end)
    end

    -- Adds a source, or replaces the one with the same name.
    function ns.Requests.Register(name, order, fn)
        local found
        for _, s in ipairs(R.sources) do
            if s.name == name then found = s end
        end
        if found then
            found.order, found.fn = order, fn
        else
            R.sources[#R.sources + 1] = { name = name, order = order, fn = fn }
        end
        table.sort(R.sources, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            return a.name < b.name
        end)
        ns.Requests.Changed(name)
    end

    function ns.Requests.OnChange(fn) R.listeners[#R.listeners + 1] = fn end

    -- Whether any addon registered a source.
    function ns.Requests.Any() return #R.sources > 0 end

    -- What guid keeps for every source: { [itemID] = { count, reason } }, counts added,
    -- the earliest source's reason.
    function ns.Requests.Keep(guid)
        local out = {}
        for _, s in ipairs(R.sources) do
            for id, k in pairs((result(s).keep or {})[guid] or {}) do
                local o = out[id]
                if o then
                    o.count = o.count + (k.count or 0)
                else
                    out[id] = { count = k.count or 0, reason = k.reason }
                end
            end
        end
        return out
    end

    -- Every source's rows mailing from guid, in source order (copies).
    function ns.Requests.Sends(guid)
        local out = {}
        for _, s in ipairs(R.sources) do
            for _, row in ipairs(result(s).sends or {}) do
                if row.from == guid then
                    local copy = {}
                    for k, v in pairs(row) do copy[k] = v end
                    out[#out + 1] = copy
                end
            end
        end
        return out
    end

    -- { [guid] = { [itemID] = count } }: what sources before `name` keep on, or send
    -- from, each character.
    function ns.Requests.ClaimedBefore(name)
        local out = {}
        local function add(guid, id, n)
            if not (guid and id) then return end
            out[guid] = out[guid] or {}
            out[guid][id] = (out[guid][id] or 0) + (n or 0)
        end
        for _, s in ipairs(R.sources) do
            if s.name == name then break end
            local res = result(s)
            for guid, items in pairs(res.keep or {}) do
                for id, k in pairs(items) do add(guid, id, k.count) end
            end
            for _, row in ipairs(res.sends or {}) do add(row.from, row.itemID, row.claim or row.count) end
        end
        return out
    end
end

-- Edit Mode for addon frames that stay on screen (bars, HUD panels). Blizzard's Edit Mode
-- has no place for addon frames: adding one to its systems or its magnetism list taints
-- Edit Mode, which moves the protected action bars. So this imitates it. While Edit Mode
-- is open the frame shows Blizzard's highlight and its label and can be dragged; outside
-- it the frame stays put. With Edit Mode's Snap ticked, a drop snaps to the grid and to
-- the edges and centres of the screen, Blizzard's frames and other addons' frames (only
-- their positions are read). The position is saved per character, not per layout.
ns.EditMode = {}

-- How far to move rect { left, bottom, width, height } so its nearest edge or centre
-- lands on one of lines { x = {...}, y = {...} }, per axis; 0 when none is within range.
function ns.EditMode.Snap(rect, lines, range)
    local function axis(low, size, targets)
        local best, move = range + 1, 0
        for _, here in ipairs({ low, low + size / 2, low + size }) do
            for _, there in ipairs(targets or {}) do
                local d = math.abs(there - here)
                if d < best then best, move = d, there - here end
            end
        end
        return best <= range and move or 0
    end
    return axis(rect.left, rect.width, lines.x), axis(rect.bottom, rect.height, lines.y)
end

-- Frames using this, across every addon's copy of Common.lua, to snap to each other.
_G.AddOnEditModeFrames = _G.AddOnEditModeFrames or {}

-- Same nine-slice layout and atlases Edit Mode uses for its own frames.
local EDIT_HIGHLIGHT = {
    ["TopRightCorner"] = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = 8, y = 8 },
    ["TopLeftCorner"] = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = -8, y = 8 },
    ["BottomLeftCorner"] = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = -8, y = -8 },
    ["BottomRightCorner"] = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = 8, y = -8 },
    ["TopEdge"] = { atlas = "_%s-NineSlice-EdgeTop" },
    ["BottomEdge"] = { atlas = "_%s-NineSlice-EdgeBottom" },
    ["LeftEdge"] = { atlas = "!%s-NineSlice-EdgeLeft" },
    ["RightEdge"] = { atlas = "!%s-NineSlice-EdgeRight" },
    ["Center"] = { atlas = "%s-NineSlice-Center", x = -8, y = 8, x1 = 8, y1 = -8 },
}
local EDIT_KIT = "editmode-actionbar-highlight"

-- A frame's rect in UIParent units: left, bottom, width, height (nil when it has none).
local function uiRect(f)
    local l, b, w, h = f:GetRect()
    if not l then return end
    local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return l * k, b * k, w * k, h * k
end

-- Where a frame dropped in Edit Mode may snap to, in UIParent units.
local function snapLines(self)
    local lines = { x = {}, y = {} }
    local function add(f)
        if f == self or not (f.IsVisible and f:IsVisible()) then return end
        local l, b, w, h = uiRect(f)
        if not l then return end
        table.insert(lines.x, l); table.insert(lines.x, l + w / 2); table.insert(lines.x, l + w)
        table.insert(lines.y, b); table.insert(lines.y, b + h / 2); table.insert(lines.y, b + h)
    end
    add(UIParent)
    local magnets = _G.EditModeMagnetismManager
    for f in pairs(magnets and magnets.magneticFrames or {}) do add(f) end
    for f in pairs(_G.AddOnEditModeFrames) do add(f) end
    local grid = magnets and magnets.magneticGridLines
    if grid then
        for _, x in pairs(grid.vertical or {}) do table.insert(lines.x, x) end
        for _, y in pairs(grid.horizontal or {}) do table.insert(lines.y, y) end
    end
    return lines
end

-- Makes `frame` (parented to UIParent) movable in Edit Mode and places it where it was
-- saved. opts: label (shown on the highlight), save (the position is kept as <save>Point,
-- <save>X, <save>Y in opts.saveIn, default ns.settings, where ns.DEFAULTS must hold
-- them), onMoved().
function ns.EditMode.Add(frame, opts)
    local saved = opts.saveIn or ns.settings
    local key = opts.save
    local point = saved[key .. "Point"] or "CENTER"
    frame:ClearAllPoints()
    frame:SetPoint(point, UIParent, point, saved[key .. "X"] or 0, saved[key .. "Y"] or 0)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)

    local overlay = CreateFrame("Frame", nil, frame, "NineSliceCodeTemplate")
    overlay:SetAllPoints()
    overlay:SetFrameLevel(frame:GetFrameLevel() + 50) -- over the frame's buttons
    if C_Texture.GetAtlasInfo(EDIT_KIT .. "-NineSlice-Corner") then
        NineSliceUtil.ApplyLayout(overlay, EDIT_HIGHLIGHT, EDIT_KIT)
    else
        local t = overlay:CreateTexture(nil, "OVERLAY")
        t:SetAllPoints()
        t:SetColorTexture(0.25, 0.55, 1, 0.3)
    end
    overlay.Label = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    overlay.Label:SetPoint("CENTER")
    overlay.Label:SetText(opts.label or "")
    overlay:EnableMouse(true)
    overlay:RegisterForDrag("LeftButton")
    overlay:SetScript("OnDragStart", function() frame:StartMoving() end)
    overlay:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local p, _, _, x, y = frame:GetPoint()
        local manager = _G.EditModeManagerFrame
        if manager and manager:IsSnapEnabled() then
            local l, b, w, h = uiRect(frame)
            local magnets = _G.EditModeMagnetismManager
            local range = ((magnets and magnets.magnetismRange) or 8) / UIParent:GetEffectiveScale()
            local dx, dy = ns.EditMode.Snap({ left = l, bottom = b, width = w, height = h }, snapLines(frame), range)
            local k = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
            x, y = x + dx * k, y + dy * k
            frame:ClearAllPoints()
            frame:SetPoint(p, UIParent, p, x, y)
        end
        saved[key .. "Point"], saved[key .. "X"], saved[key .. "Y"] = p, x, y
        if opts.onMoved then opts.onMoved() end
    end)
    overlay:Hide()
    frame.EditModeOverlay = overlay
    _G.AddOnEditModeFrames[frame] = true

    EventRegistry:RegisterCallback("EditMode.Enter", function() overlay:Show() end, overlay)
    EventRegistry:RegisterCallback("EditMode.Exit", function() overlay:Hide() end, overlay)
    local manager = _G.EditModeManagerFrame
    if manager and manager:IsEditModeActive() then overlay:Show() end
    return overlay
end

-- A scrolling list (WowScrollBoxList, MinimalScrollBar on its right) inside `parent`,
-- usually a window's Inset. Returns the box (give it rows with SetDataProvider) and
-- its scroll bar.
--   opts.init(row, data)  fills a row (rows are reused: set everything each time)
--   opts.extent           row height, or function(dataIndex, data) for varying ones
--   opts.template         the row's frame type or template, default "Button"
--   opts.left, opts.top, opts.right, opts.bottom
--                         insets from parent's edges (4, 4, 22, 4); right leaves room
--                         for the bar
--   opts.gap              between the list and its bar, default 6
function ns.ScrollList(parent, opts)
    local box = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
    box:SetPoint("TOPLEFT", opts.left or 4, -(opts.top or 4))
    box:SetPoint("BOTTOMRIGHT", -(opts.right or 22), opts.bottom or 4)
    local gap = opts.gap or 6
    local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", box, "TOPRIGHT", gap, 0)
    bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", gap, 0)
    local view = CreateScrollBoxListLinearView()
    if type(opts.extent) == "function" then
        view:SetElementExtentCalculator(opts.extent)
    else
        view:SetElementExtent(opts.extent)
    end
    view:SetElementInitializer(opts.template or "Button", opts.init)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
    return box, bar
end

-- Popups -------------------------------------------------------------------------

-- Questions in the game's StaticPopup: one "<ADDON>_CONFIRM" and one "<ADDON>_PROMPT"
-- dialog per addon, defined on first use. Both close with Esc.

-- Asks a yes/no question (the whole text, already formatted); onYes runs on Yes.
function ns.Confirm(question, onYes)
    local which = ADDON:upper() .. "_CONFIRM"
    if not StaticPopupDialogs[which] then
        StaticPopupDialogs[which] = {
            text = "%s",
            button1 = YES,
            button2 = NO,
            OnAccept = function(_, data) data.onYes() end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
        }
    end
    StaticPopup_Show(which, question, nil, { onYes = onYes })
end

-- Asks for a line of text; Accept or Enter gives it to opts.onAccept(text).
--   opts.text        the question, already formatted
--   opts.default     the box's starting text, selected so typing replaces it
--   opts.maxLetters  default 255
--   opts.numeric     digits only
-- The game's popups share one edit box, so numeric is set on every show and turned off
-- again on hide.
function ns.Prompt(opts)
    local which = ADDON:upper() .. "_PROMPT"
    local info = StaticPopupDialogs[which]
    if not info then
        info = {
            text = "%s",
            button1 = ACCEPT,
            button2 = CANCEL,
            hasEditBox = 1,
            OnShow = function(dialog, data)
                local box = dialog:GetEditBox()
                box:SetNumeric(data.numeric and true or false)
                box:SetText(data.default or "")
                box:HighlightText()
                box:SetFocus()
            end,
            OnHide = function(dialog) dialog:GetEditBox():SetNumeric(false) end,
            OnAccept = function(dialog, data) data.onAccept(dialog:GetEditBox():GetText() or "") end,
            EditBoxOnEnterPressed = function(box, data)
                data.onAccept(box:GetText() or "")
                box:GetParent():Hide()
            end,
            EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
        }
        StaticPopupDialogs[which] = info
    end
    info.maxLetters = opts.maxLetters or 255 -- read by every show
    StaticPopup_Show(which, opts.text, nil, opts)
end

-- Allow/block lists --------------------------------------------------------------

-- A saved list of names (spells, buffs, items: anything with a name) that an addon
-- acts on, or leaves alone. "block" mode: everything except the listed names;
-- "allow" mode: only the listed names. Names match case-insensitively; the list
-- keeps the spelling they were added with.
local Filter = {}
Filter.__index = Filter
ns.Filter = Filter

-- data: the saved table, filled in: { mode = "block" | "allow", names = { [name] = true } }.
-- opts (for the window): title, frameName (a global name, unique), checkLabel (the
-- column over the ticks, e.g. "Glow"), blockText / allowText (what each mode means),
-- candidates() (a list of { name = , note = } offered in the window besides the
-- listed names) and onChange() (after any change).
function Filter.New(data, opts)
    data.mode = data.mode == "allow" and "allow" or "block"
    data.names = data.names or {}
    return setmetatable({ data = data, opts = opts or {} }, Filter)
end

-- The name in text: trimmed, and the [Name] of a pasted spell or item link.
function Filter.ParseName(text)
    if type(text) ~= "string" then return nil end
    text = text:match("|h%[(.-)%]|h") or text:match("^%s*%[(.-)%]%s*$") or text
    text = text:match("^%s*(.-)%s*$")
    return text ~= "" and text or nil
end

-- The listed spelling of name, or nil.
function Filter:Find(name)
    if type(name) ~= "string" then return nil end
    if self.data.names[name] then return name end
    local lower = name:lower()
    for listed in pairs(self.data.names) do
        if listed:lower() == lower then return listed end
    end
end

function Filter:Listed(name)
    return self:Find(name) ~= nil
end

-- Whether the addon acts on name.
function Filter:Allows(name)
    if self.data.mode == "allow" then return self:Listed(name) end
    return not self:Listed(name)
end

local function changed(self)
    if self.opts.onChange then self.opts.onChange() end
    if self.Refresh then self:Refresh() end
end

function Filter:SetListed(name, listed)
    local found = self:Find(name)
    if listed and not found then
        self.data.names[name] = true
    elseif not listed and found then
        self.data.names[found] = nil
    else
        return
    end
    changed(self)
end

-- Makes the addon act on name (allowed) or not, whichever mode the list is in.
function Filter:SetAllowed(name, allowed)
    self:SetListed(name, (self.data.mode == "allow") == (allowed and true or false))
end

function Filter:SetMode(mode)
    if mode ~= "allow" then mode = "block" end
    if self.data.mode == mode then return end
    self.data.mode = mode
    changed(self)
end

-- The listed names, sorted.
function Filter:Names()
    local list = {}
    for name in pairs(self.data.names) do list[#list + 1] = name end
    table.sort(list, function(a, b) return a:lower() < b:lower() end)
    return list
end

-- Rows for the window: listed names and candidates, once each, sorted by name.
-- { name, note, listed, allowed }.
function Filter:Rows()
    local rows, byLower = {}, {}
    local function add(name, note)
        local lower = name:lower()
        local row = byLower[lower]
        if not row then
            row = { name = self:Find(name) or name }
            byLower[lower] = row
            rows[#rows + 1] = row
        end
        row.note = row.note or note
    end
    for name in pairs(self.data.names) do add(name) end
    if self.opts.candidates then
        for _, c in ipairs(self.opts.candidates() or {}) do
            if c.name then add(c.name, c.note) end
        end
    end
    for _, row in ipairs(rows) do
        row.listed = self:Listed(row.name)
        row.allowed = self:Allows(row.name)
    end
    table.sort(rows, function(a, b) return a.name:lower() < b.name:lower() end)
    return rows
end

-- The window: the mode, a box to add a name, and every listed and offered name with a
-- tick for whether the addon acts on it.
local FILTER_W, FILTER_ROWS, FILTER_ROW_H = 360, 14, 22

local function filterRow(self, row, d)
    if not row.Check then
        row.Check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        row.Check:SetSize(22, 22)
        row.Check:SetPoint("LEFT", 2, 0)
        row.Remove = CreateFrame("Button", nil, row, "UIPanelCloseButtonNoScripts")
        row.Remove:SetSize(20, 20)
        row.Remove:SetPoint("RIGHT", -2, 0)
        row.Note = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        row.Note:SetPoint("RIGHT", row.Remove, "LEFT", -4, 0)
        row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.Name:SetPoint("LEFT", row.Check, "RIGHT", 4, 0)
        row.Name:SetPoint("RIGHT", row.Note, "LEFT", -6, 0)
        row.Name:SetJustifyH("LEFT")
        row.Name:SetWordWrap(false)
    end
    row.Check:SetChecked(d.allowed)
    row.Check:SetScript("OnClick", function(b) self:SetAllowed(d.name, b:GetChecked()) end)
    row.Name:SetText(d.name)
    row.Note:SetText(d.note or (d.listed and "listed" or ""))
    row.Remove:SetShown(d.listed)
    row.Remove:SetScript("OnClick", function() self:SetListed(d.name, false) end)
    row.Remove:SetScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetText("Take off the list")
        GameTooltip:Show()
    end)
    row.Remove:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function Filter:CreateWindow()
    local opts = self.opts
    local f = ns.NewWindow({
        name = opts.frameName,
        title = opts.title,
        width = FILTER_W,
        height = 150 + FILTER_ROWS * FILTER_ROW_H,
        save = "window", -- kept with the list: data.windowPoint, windowX, windowY
        saveIn = self.data,
    })

    f.Mode = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.Mode:SetSize(FILTER_W - 24, 22)
    f.Mode:SetPoint("TOPLEFT", 12, -30)
    f.Mode:SetScript("OnClick", function()
        self:SetMode(self.data.mode == "allow" and "block" or "allow")
    end)
    f.Explain = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.Explain:SetPoint("TOPLEFT", f.Mode, "BOTTOMLEFT", 2, -6)
    f.Explain:SetPoint("RIGHT", f, "RIGHT", -14, 0)
    f.Explain:SetJustifyH("LEFT")

    f.Input = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.Input:SetSize(FILTER_W - 110, 20)
    f.Input:SetPoint("TOPLEFT", f.Mode, "BOTTOMLEFT", 6, -40)
    f.Input:SetAutoFocus(false)
    f.Add = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.Add:SetSize(80, 22)
    f.Add:SetPoint("LEFT", f.Input, "RIGHT", 8, 0)
    f.Add:SetText("Add")
    local function add()
        local name = Filter.ParseName(f.Input:GetText())
        if name then self:SetListed(name, true) end
        f.Input:SetText("")
        f.Input:ClearFocus()
    end
    f.Add:SetScript("OnClick", add)
    f.Input:SetScript("OnEnterPressed", add)
    f.Input:SetScript("OnEscapePressed", f.Input.ClearFocus)

    f.Inset:ClearAllPoints()
    f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -122)
    f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 8)
    f.Head = f:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    f.Head:SetPoint("BOTTOMLEFT", f.Inset, "TOPLEFT", 6, 3)
    f.Head:SetText(opts.checkLabel or "On")

    f.List = ns.ScrollList(f.Inset, {
        extent = FILTER_ROW_H,
        template = "Frame",
        init = function(row, d) filterRow(self, row, d) end,
    })

    f.Empty = f.Inset:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    f.Empty:SetPoint("CENTER")
    f.Empty:SetWidth(FILTER_W - 60)
    f.Empty:SetText("Nothing here yet. Type a name above to add it.")

    f:SetScript("OnShow", function() self:Refresh() end)
    self.frame = f
end

function Filter:Refresh()
    local f = self.frame
    if not (f and f:IsShown()) then return end
    local allow = self.data.mode == "allow"
    f.Mode:SetText(allow and "Mode: only the ticked ones (click to switch)"
        or "Mode: all except the unticked ones (click to switch)")
    f.Explain:SetText((allow and self.opts.allowText or self.opts.blockText) or "")
    local rows = self:Rows()
    f.List:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
    f.Empty:SetShown(#rows == 0)
end

function Filter:Open()
    if not self.frame then self:CreateWindow() end
    self.frame:Show()
    self.frame:Raise()
end

function Filter:Toggle()
    if not self.frame then self:CreateWindow() end
    self.frame:SetShown(not self.frame:IsShown())
end
