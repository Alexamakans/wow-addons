-- One-key fishing: the fishing key casts, puts a lure on the pole when it has
-- none, and reels in once the line is out.
--
-- While a fishing pole is equipped (and only out of combat) the key gets an
-- override binding:
--   * line not out: it clicks a secure button that casts Fishing, or uses
--     the best lure on the pole first. Items can only be used from a key
--     press, so putting on a lure takes a press of its own.
--   * line out (the Fishing channel): INTERACTTARGET. With soft-target
--     interact on, the bobber is the interact target, so the same key reels
--     it in.
-- Override bindings can't change in combat. They are cleared when combat
-- starts and set again when it ends, so the key works normally in a fight.
--
-- CVars changed while armed (soft-target interact, splash boost) are restored
-- when the pole comes off, fishing is turned off or you log out.
local _, ns = ...
local Fishing = {}
ns.Fishing = Fishing

local FISHING_SKILL_LINE = 356
local FISHING_SPELL = 7620  -- every rank is named "Fishing"; casting by name uses the highest
local WEAPON_CLASS, FISHING_POLE_SUBCLASS = 2, 20  -- Enum.ItemClass.Weapon, Enum.ItemWeaponSubclass.Fishingpole
local MAINHAND = 16         -- INVSLOT_MAINHAND
local TICK = 1              -- seconds between checks for lure expiry and the like

-- Lures, best first. Bonus to Fishing, and the Fishing skill needed
-- (RequiredSkillRank in ItemSparse, builds 1.60.1.70790 and 70938).
ns.LURES = {
    { item = 6533, bonus = 100, skill = 100 }, -- Aquadynamic Fish Attractor
    { item = 6532, bonus = 75, skill = 100 },  -- Bright Baubles
    { item = 7307, bonus = 75, skill = 100 },  -- Flesh Eating Worm
    { item = 6811, bonus = 50, skill = 50 },   -- Aquadynamic Fish Lens
    { item = 6530, bonus = 50, skill = 50 },   -- Nightcrawlers
    { item = 6529, bonus = 25, skill = 0 },    -- Shiny Bauble
}

-- Make the bobber the soft interact target from anywhere you can cast to.
local INTERACT_CVARS = { softTargetInteract = "3", SoftTargetInteractArc = "2", SoftTargetInteractRange = "30" }
-- Make the splash easy to hear. Addons can't tell your splash from other
-- players' (same sound file, no bite event), so the closest thing is hearing
-- from your character and muffling distant sounds: your bobber is usually
-- the nearest one.
local SPLASH_CVARS = {
    Sound_EnableSFX = "1", Sound_SFXVolume = "1", Sound_MusicVolume = "0", Sound_AmbienceVolume = "0",
    Sound_ListenerAtCharacter = "1", Sound_EnablePositionalLowPassFilter = "1",
}

local owner = CreateFrame("Frame")
local button = CreateFrame("Button", "FishingKeyButton", UIParent, "SecureActionButtonTemplate")
button:RegisterForClicks("AnyDown", "AnyUp")
button:SetAttribute("useOnKeyDown", true)

local channeling = false
local bound         -- what the key is bound to: nil or "cast:<key>" / "reel:<key>"
local buttonAction  -- the button's current spell or macro text
local hadLure = false

-- Game state ---------------------------------------------------------------------

function Fishing.HasPole()
    local id = GetInventoryItemID("player", MAINHAND)
    if not id or ns.IsSecret(id) then return false end
    local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(id)
    return classID == WEAPON_CLASS and subclassID == FISHING_POLE_SUBCLASS
end

-- Fishing skill: rank, bonus from gear and lure, max. nil if not learned.
function Fishing.Skill()
    local info = C_SkillInfo.GetSkillLineInfoByID(FISHING_SKILL_LINE)
    if not info or ns.IsSecret(info.rank) or not info.rank or info.rank == 0 then return nil end
    return info.rank, info.modifier or 0, info.maxRank
end

function Fishing.SpellName()
    return C_Spell.GetSpellName(FISHING_SPELL) or "Fishing"
end

local function isFishingSpell(spellID)
    if not spellID or ns.IsSecret(spellID) then return false end
    return C_Spell.GetSpellName(spellID) == Fishing.SpellName()
end

-- Seconds left on the pole's lure, or nil when it has none.
function Fishing.LureTimeLeft()
    if not Fishing.HasPole() then return nil end
    local enchant = C_PaperDollInfo.GetTemporaryEnchantmentInfo(MAINHAND)
    if not enchant or ns.IsSecret(enchant.remainingTimeMs) then return nil end
    return enchant.remainingTimeMs / 1000
end

-- Best lure in your bags that your skill allows.
function Fishing.BestLure(rank)
    for _, lure in ipairs(ns.LURES) do
        if rank >= lure.skill and C_Item.GetItemCount(lure.item) > 0 then return lure end
    end
    return nil
end

function Fishing.ItemName(id)
    return ns.ItemName(id) or ("item " .. id) -- asked for, so the next update shows it
end

-- The lure the next press puts on, or nil if it casts.
function Fishing.LureToApply()
    if not ns.settings.lures or Fishing.LureTimeLeft() then return nil end
    local rank = Fishing.Skill()
    return rank and Fishing.BestLure(rank)
end

-- Why the key isn't taken over right now, or nil.
function Fishing:Blocker()
    if not ns.settings.enabled then return "one-key fishing is off" end
    if InCombatLockdown() then return "in combat" end
    if not Fishing.HasPole() then return "no fishing pole equipped" end
    if not Fishing.Skill() then return "you don't know Fishing" end
    return nil
end

-- CVars ---------------------------------------------------------------------------

-- Sets the wanted CVars, remembering the originals, and puts back any
-- remembered CVar that is no longer wanted.
local function applyCVars(armed)
    local want = {}
    if armed then
        for k, v in pairs(INTERACT_CVARS) do want[k] = v end
        if ns.settings.splashBoost then
            for k, v in pairs(SPLASH_CVARS) do want[k] = v end
        end
    end
    local saved = ns.state.cvars
    for name, value in pairs(want) do
        local current = GetCVar(name)
        if current ~= nil then -- skip CVars this client doesn't have
            if saved[name] == nil then saved[name] = current end
            -- Compare as numbers when possible: the client may report "1.0" for "1".
            local same = current == value or (tonumber(current) and tonumber(current) == tonumber(value))
            if not same then SetCVar(name, value) end
        end
    end
    for name, original in pairs(saved) do
        if want[name] == nil then
            SetCVar(name, original)
            saved[name] = nil
        end
    end
end

-- Key binding -------------------------------------------------------------------------

local function setBinding(mode)
    local key = ns.settings.key
    local want = mode and (mode .. ":" .. key)
    if want == bound then return end
    ClearOverrideBindings(owner)
    if mode == "cast" then
        SetOverrideBindingClick(owner, true, key, button:GetName(), "LeftButton")
    elseif mode == "reel" then
        SetOverrideBinding(owner, true, key, "INTERACTTARGET")
    end
    bound = want
    ns.Debug("key " .. key .. ": " .. (mode or "normal"))
end

local function updateButton()
    local lure = Fishing.LureToApply()
    local action = lure and ("/use item:" .. lure.item .. "\n/use " .. MAINHAND) or Fishing.SpellName()
    if action == buttonAction then return end
    if lure then
        button:SetAttribute("type", "macro")
        button:SetAttribute("macrotext", action)
    else
        button:SetAttribute("type", "spell")
        button:SetAttribute("spell", action)
    end
    buttonAction = action
end

function Fishing:Refresh()
    if not ns.settings then return end    -- events before ADDON_LOADED
    if InCombatLockdown() then return end -- PLAYER_REGEN_ENABLED refreshes
    local armed = self:Blocker() == nil
    applyCVars(armed)
    if not armed then
        setBinding(nil)
    elseif channeling then
        setBinding("reel")
    else
        updateButton()
        setBinding("cast")
    end
end

function Fishing.RestoreCVars()
    applyCVars(false)
end

-- Status ------------------------------------------------------------------------------

function Fishing:Status()
    local parts = {}
    local blocker = self:Blocker()
    parts[1] = blocker and ("key " .. ns.settings.key .. " not in use: " .. blocker)
        or ("press " .. ns.settings.key .. " to fish")
    local rank, bonus, max = Fishing.Skill()
    if rank then
        parts[#parts + 1] = ("skill %d%s/%d"):format(rank, bonus ~= 0 and (" (+" .. bonus .. ")") or "", max)
    end
    local left = Fishing.LureTimeLeft()
    if left then
        parts[#parts + 1] = ("lure %d:%02d left"):format(math.floor(left / 60), math.floor(left % 60))
    elseif Fishing.HasPole() then
        local lure = rank and Fishing.BestLure(rank)
        parts[#parts + 1] = lure and ("no lure (best in bags: " .. Fishing.ItemName(lure.item) .. ")") or "no lure"
    end
    return table.concat(parts, "; ")
end

-- Events ------------------------------------------------------------------------------

local function checkLure()
    -- Wait out combat, so a lure that runs out in a fight is reported after it.
    if InCombatLockdown() then return end
    local has = Fishing.LureTimeLeft() ~= nil
    if hadLure and not has and Fishing:Blocker() == nil then
        local lure = Fishing.LureToApply()
        ns.Print("your lure ran out." .. (lure
            and (" Press " .. ns.settings.key .. " to put on " .. Fishing.ItemName(lure.item) .. ".") or ""))
    end
    hadLure = has
end

function Fishing:Tick()
    checkLure()
    self:Refresh()
end

ns.On("PLAYER_LOGIN", function()
    Fishing:Refresh()
    C_Timer.NewTicker(TICK, function() Fishing:Tick() end)
end)

for _, event in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED", "PLAYER_REGEN_ENABLED" }) do
    ns.On(event, function() Fishing:Refresh() end)
end

ns.On("UNIT_INVENTORY_CHANGED", function(unit)
    if unit == "player" then Fishing:Refresh() end
end)

-- Combat lockdown starts right after this event; clear the key while we still can.
ns.On("PLAYER_REGEN_DISABLED", function()
    ClearOverrideBindings(owner)
    bound = nil
end)

ns.On("PLAYER_LOGOUT", function() Fishing.RestoreCVars() end)

ns.On("UNIT_SPELLCAST_CHANNEL_START", function(unit, _, spellID)
    if unit ~= "player" or not isFishingSpell(spellID) then return end
    channeling = true
    ns.Stats:OnCast()
    Fishing:Refresh()
end)

ns.On("UNIT_SPELLCAST_CHANNEL_STOP", function(unit, _, spellID)
    if unit ~= "player" or not channeling then return end
    if spellID and not ns.IsSecret(spellID) and not isFishingSpell(spellID) then return end
    channeling = false
    ns.Stats:OnCastEnd()
    Fishing:Refresh()
end)

ns.On("LOOT_READY", function(autoloot)
    if not IsFishingLoot() then return end
    local loot = {}
    for i = 1, GetNumLootItems() do
        local _, name, quantity = GetLootSlotInfo(i)
        if name and not ns.IsSecret(name) then
            loot[#loot + 1] = { name = name, link = GetLootSlotLink(i), quantity = quantity or 1 }
        end
    end
    ns.Stats:OnCatch(loot)
    if ns.settings.autoLoot and not autoloot then
        for i = GetNumLootItems(), 1, -1 do LootSlot(i) end
    end
end)

-- Test hook (tests/run.lua).
function Fishing._Button() return button end
