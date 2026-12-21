-- Disenchant the next tagged item: a hidden secure button, ItemTagsDisenchant, that casts
-- Disenchant on the first bag item with the disenchant tag. Used from a macro
-- (/click ItemTagsDisenchant) or the key binding in Bindings.xml.
--
-- The button holds the spell plus target-bag/target-slot. Blizzard's secure click handler
-- uses that slot only when the cast left the spell waiting for an item
-- (SpellCanTargetItem), so a failed cast never uses, equips or sells the item.
-- Attributes can't change in combat: the target is picked again once combat ends.
local _, ns = ...
local Disenchant = { AUTO = 0, NONE = -1 }
ns.Disenchant = Disenchant

local SPELL = 13262 -- Disenchant
local BAGS = { 0, 1, 2, 3, 4 }
local WEAPON, ARMOR = 2, 4
local UNCOMMON, EPIC = 2, 4

-- The tag to disenchant: the one chosen in the options, else (also when the chosen one
-- was deleted) a tag named "DE" in any case. nil for None or no such tag.
function Disenchant.TagID()
    local chosen = ns.settings and ns.settings.disenchantTag or Disenchant.AUTO
    if chosen == Disenchant.NONE then return nil end
    if chosen ~= Disenchant.AUTO and ns.Tags:Get(chosen) then return chosen end
    for _, t in ipairs(ns.Tags:List()) do
        if t.name:lower() == "de" then return t.id end
    end
    return nil
end

-- Uncommon to epic weapons and armour: the only things Disenchant takes.
local function disenchantable(itemID, quality)
    if type(quality) ~= "number" or quality < UNCOMMON or quality > EPIC then return false end
    local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(itemID)
    return classID == WEAPON or classID == ARMOR
end

-- bag, slot of the first item in the backpack, then bags 1 to 4, that has the tag and
-- can be disenchanted, skipping items locked by ItemLock (its saved ItemLockItems, so
-- ItemLock isn't needed) and by the client (mid-cast, on the cursor). nil if none.
function Disenchant.FindTarget(tagID)
    if not tagID then return nil end
    local locks = type(ItemLockItems) == "table" and ItemLockItems or {}
    for _, bag in ipairs(BAGS) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and not ns.IsSecret(id) and not ns.IsSecret(info.isLocked) and not info.isLocked
                and locks[id] ~= true then
                local tag = ns.Tags:ItemTag(id)
                if tag and tag.id == tagID and disenchantable(id, info.quality) then return bag, slot end
            end
        end
    end
    return nil
end

local button = CreateFrame("Button", "ItemTagsDisenchant", UIParent, "SecureActionButtonTemplate")
button:RegisterForClicks("AnyDown", "AnyUp")
-- /click sends an up click and the binding both, so act on the up click only.
button:SetAttribute("useOnKeyDown", false)
button:SetAttribute("spell", SPELL)
Disenchant.button = button

BINDING_HEADER_ITEMTAGS = "ItemTags"
_G["BINDING_NAME_CLICK ItemTagsDisenchant:LeftButton"] = "Disenchant next tagged item"

-- Points the button at the current target, or clears its action when there is none.
function Disenchant.Update()
    if InCombatLockdown() then return end -- PLAYER_REGEN_ENABLED updates
    local bag, slot = Disenchant.FindTarget(Disenchant.TagID())
    button:SetAttribute("type", bag and "spell" or nil)
    button:SetAttribute("target-bag", bag)
    button:SetAttribute("target-slot", slot)
end

ns.Tags:OnChange(Disenchant.Update)
ns.OnLoaded(Disenchant.Update)
ns.On("BAG_UPDATE_DELAYED", Disenchant.Update)
ns.On("ITEM_LOCK_CHANGED", Disenchant.Update)
ns.On("PLAYER_REGEN_ENABLED", Disenchant.Update)
