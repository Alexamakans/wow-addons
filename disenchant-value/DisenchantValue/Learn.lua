local _, ns = ...
-- Learning from your own disenchants. A loot window is recorded only when it follows a
-- Disenchant cast (spell 13262) that finished on a known item, so a corpse or chest is
-- never counted. Which item was cast on comes from the bag click during targeting.

local DISENCHANT = 13262
local PAIR_WINDOW = 0.5 -- seconds between the targeting click and the cast being sent
local LOOT_WINDOW = 1.5 -- seconds from a finished cast to its loot window

local function clean(v)
    if v == nil or ns.IsSecret(v) then return nil end
    return v
end

local sent  -- the latest Disenchant cast sent: { castGUID, name, time, itemID }
local click -- the latest bag click while targeting: { itemID, time }
local done  -- a finished Disenchant: { itemID, time }

-- Joins the click and the cast (either may have come first) when they are close enough
-- and, if both names are known, the clicked item's name is the cast's target. Without a
-- target name only a click that came before the cast is accepted. The click is used up
-- either way, so it is never paired twice.
local function pair()
    if not sent or sent.itemID or not click then return end
    local c = click
    if math.abs(sent.time - c.time) > PAIR_WINDOW then return end
    local name = ns.ItemName(c.itemID)
    if name and sent.name then
        if name ~= sent.name then
            sent = nil
            click = nil
            return
        end
    elseif not sent.name and c.time > sent.time then
        return
    end
    sent.itemID = c.itemID
    click = nil
end

hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
    local id = clean(C_Container.GetContainerItemID(bag, slot))
    if not id then return end
    click = { itemID = id, time = GetTime() }
    pair()
end)

ns.On("UNIT_SPELLCAST_SENT", function(unit, target, castGUID, spellID)
    if unit ~= "player" or clean(spellID) ~= DISENCHANT then return end
    sent = { castGUID = clean(castGUID), name = clean(target), time = GetTime() }
    pair()
    click = nil
end)

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, castGUID, spellID)
    if unit ~= "player" or clean(spellID) ~= DISENCHANT then return end
    castGUID = clean(castGUID)
    if not sent or (castGUID and sent.castGUID and sent.castGUID ~= castGUID) then return end
    if sent.itemID then done = { itemID = sent.itemID, time = GetTime() } end
    sent = nil
end)

local function failed(unit, castGUID, spellID)
    if unit ~= "player" or clean(spellID) ~= DISENCHANT then return end
    castGUID = clean(castGUID)
    if sent and not (castGUID and sent.castGUID and sent.castGUID ~= castGUID) then sent = nil end
end
ns.On("UNIT_SPELLCAST_FAILED", failed)
ns.On("UNIT_SPELLCAST_INTERRUPTED", failed)

ns.On("LOOT_OPENED", function()
    local d = done
    done = nil
    if not d or GetTime() - d.time > LOOT_WINDOW then return end
    local bracket = ns.BracketOf(d.itemID)
    if not bracket then return end
    local drops = {}
    for slot = 1, GetNumLootItems() or 0 do
        if GetLootSlotType(slot) == Enum.LootSlotType.Item then
            local link = clean(GetLootSlotLink(slot))
            local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
            local _, _, quantity = GetLootSlotInfo(slot)
            if id then drops[id] = (drops[id] or 0) + (clean(quantity) or 1) end
        end
    end
    if next(drops) == nil then return end
    ns.Record(DisenchantValueDB.learned, bracket, drops)
end)
