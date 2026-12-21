-- Watching loot windows. Each window is recorded once, when it opens: every item in it
-- (what dropped, taken or not) and the money you get while it is open. A corpse or
-- object already counted (reopened, or a /reload while it lies there) is skipped.
local _, ns = ...

local Source = ns.Source

local Loot = {}
ns.Loot = Loot

local CAST_WINDOW = 1.5 -- seconds from a finished cast to its loot window

local function clean(v)
    if v == nil or ns.IsSecret(v) then return nil end
    return v
end

-- Names ------------------------------------------------------------------------

-- Remembers the name of an NPC unit, so its corpse can be named later.
local function learnUnit(unit)
    local guid = clean(UnitGUID(unit))
    local kind, id = Source.FromGUID(guid)
    if kind ~= "npc" then return end
    local name = clean(UnitName(unit))
    if name and ns.store then ns.store:SetName("npc:" .. id, name) end
end

ns.On("PLAYER_TARGET_CHANGED", function() learnUnit("target") end)
ns.On("UPDATE_MOUSEOVER_UNIT", function() learnUnit("mouseover") end)
ns.On("NAME_PLATE_UNIT_ADDED", function(unit) learnUnit(unit) end)

-- Casts: a profession or ability spell that opens the window, and the name of what
-- it was cast on (world objects have no unit to read a name from).
local sent = {}     -- castGUID -> { spellID, target }
local lastCast      -- { spellID, target, time } of the latest finished cast

ns.On("UNIT_SPELLCAST_SENT", function(unit, target, castGUID, spellID)
    if unit ~= "player" then return end
    castGUID = clean(castGUID)
    if castGUID then sent[castGUID] = { spellID = clean(spellID), target = clean(target) } end
end)

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, castGUID, spellID)
    if unit ~= "player" then return end
    castGUID = clean(castGUID)
    local s = castGUID and sent[castGUID]
    sent = {}
    if s then
        lastCast = { spellID = s.spellID or clean(spellID), target = s.target, time = GetTime() }
    end
end)

-- Opened containers: the last item used from the bags.
local lastUsed -- { itemID, time }
hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
    local id = C_Container.GetContainerItemID(bag, slot)
    if id then lastUsed = { itemID = id, time = GetTime() } end
end)

-- The loot window --------------------------------------------------------------

-- The corpse or object the window belongs to: the first GUID GetLootSourceInfo gives
-- for any slot. That function has no Blizzard caller on Forever, so it is guarded.
local function lootGUID(n)
    if type(GetLootSourceInfo) ~= "function" then return nil end
    for slot = 1, n do
        local ok, guid = pcall(GetLootSourceInfo, slot)
        guid = ok and clean(guid)
        if guid then return guid end
    end
end

-- Fallback when the window doesn't say: a dead target or mouseover.
local function deadUnitGUID()
    for _, unit in ipairs({ "target", "mouseover" }) do
        if UnitExists(unit) and UnitIsDead(unit) then
            local guid = clean(UnitGUID(unit))
            if guid then return guid end
        end
    end
end

local function aliveTarget(guid)
    for _, unit in ipairs({ "target", "mouseover" }) do
        if clean(UnitGUID(unit)) == guid and not UnitIsDead(unit) then return true end
    end
    return false
end

local function recentCast()
    if lastCast and GetTime() - lastCast.time <= CAST_WINDOW then return lastCast end
end

local function tooltipName()
    if GameTooltip:IsShown() then return clean(GameTooltipTextLeft1:GetText()) end
end

local function zone()
    return clean(GetRealZoneText()) or clean(GetZoneText()) or "?"
end

-- Works out where this window came from: key, label (or nil), the key it is marked
-- counted under (a GUID, or GUID:spell; nil when it can't be told apart) and, for a
-- container item, its item ID.
local function identify(n, isFromItem)
    if isFromItem and lastUsed and GetTime() - lastUsed.time < 5 then
        local id = lastUsed.itemID
        return Source.ItemKey(id), nil, nil, id
    end
    local guid = lootGUID(n)
    local cast = recentCast()
    local kind, id = Source.FromGUID(guid)
    if not kind and IsFishingLoot() then
        return Source.FishKey(zone()), "Fishing: " .. zone()
    end
    if not kind then
        guid = deadUnitGUID()
        kind, id = Source.FromGUID(guid)
    end
    if not kind then return "unknown", "Unknown" end
    if kind == "obj" then
        return "obj:" .. id, (cast and cast.target) or tooltipName(), guid
    end
    -- An npc. A spell cast at it just before is a loot of its own when the corpse was
    -- already looted (Skinning, Herb Gathering, Mining a corpse) or the mob is alive
    -- (Pick Pocket). A spell that killed it just before looting is not.
    local spellID = cast and cast.spellID
    if spellID and not (ns.store:WasSeen(guid) or aliveTarget(guid)) then spellID = nil end
    return Source.Key(guid, spellID), nil, spellID and (guid .. ":" .. spellID) or guid
end

local current -- the open window: { key, money }

-- Recent windows whose items may still come to you (a roll ends after the window
-- closes), newest first: { key, char, left = { [itemKey] = count not yet received }, time }.
local PENDING_KEEP, PENDING_MAX = 15 * 60, 30
local pending = {}

local function addPending(key, items)
    local left = {}
    for itemKey, n in pairs(items) do left[itemKey] = n end
    table.insert(pending, 1, { key = key, char = ns.PlayerFullName(), left = left, time = GetTime() })
    pending[PENDING_MAX + 1] = nil
end

local function record(isFromItem)
    local n = GetNumLootItems() or 0
    local key, label, seenKey, fromItemID = identify(n, isFromItem)
    local now = GetServerTime()
    if seenKey and ns.store:Seen(seenKey, now) then
        current = nil
        return
    end
    lastUsed = nil
    lastCast = nil

    local items = {}
    for slot = 1, n do
        if GetLootSlotType(slot) == Enum.LootSlotType.Item then
            local link = clean(GetLootSlotLink(slot))
            local itemKey = ns.ItemKeyFromLink(link)
            local _, _, quantity, _, quality = GetLootSlotInfo(slot)
            if itemKey then
                items[itemKey] = (items[itemKey] or 0) + (clean(quantity) or 1)
                local id = tonumber(itemKey:match("^(%d+)"))
                local price = select(11, C_Item.GetItemInfo(link))
                if price then ns.store:SetVendorPrice(id, price) end
                ns.store:SetQuality(id, clean(quality))
            end
        end
    end

    if fromItemID then
        label = ns.ItemName(fromItemID)
    end
    local npcID = not label and Source.NpcID(key)
    if npcID then ns.NpcName(npcID) end -- dungeons hide unit names; the client's cache doesn't
    local where = zone()
    ns.bar.clock:Start(GetTime())
    for _, store in ipairs(ns.LiveStores()) do
        store:SetName(key, label)
        store:SetWhere(key, where)
        store:Record(ns.PlayerFullName(), key, items, 0, now)
    end
    addPending(key, items)
    current = { key = key, money = GetMoney() }
    if ns.Window then ns.Window:Refresh() end
    if ns.Bar then ns.Bar:Refresh() end
end

ns.On("LOOT_OPENED", function(_, isFromItem)
    record(isFromItem)
end)

-- Items you received: "You receive loot: [item]x2." Each is counted for the newest
-- recent window that dropped it and hasn't given you that many yet.
ns.On("CHAT_MSG_LOOT", function(text)
    text = clean(text)
    if not (text and LOOT_ITEM_SELF and LOOT_ITEM_SELF_MULTIPLE) then return end
    local link, count = Source.ParseReceived(text, LOOT_ITEM_SELF_MULTIPLE, LOOT_ITEM_SELF)
    local itemKey = ns.ItemKeyFromLink(link)
    if not itemKey then return end
    local t = GetTime()
    local changed = false
    for _, p in ipairs(pending) do
        if count <= 0 or t - p.time > PENDING_KEEP then break end
        local left = p.left[itemKey]
        if left and left > 0 then
            local take = math.min(left, count)
            p.left[itemKey] = left - take
            count = count - take
            for _, store in ipairs(ns.LiveStores()) do
                store:AddGot(p.char, p.key, itemKey, take)
            end
            changed = true
        end
    end
    if changed then
        if ns.Window then ns.Window:Refresh() end
        if ns.Bar then ns.Bar:Refresh() end
    end
end)

-- Money taken while the window is open (a group's split share arrives this way too).
ns.On("PLAYER_MONEY", function()
    if not current then return end
    local money = GetMoney()
    local gained = money - current.money
    current.money = money
    if gained > 0 then
        for _, store in ipairs(ns.LiveStores()) do
            store:AddCopper(ns.PlayerFullName(), current.key, gained)
        end
        if ns.Window then ns.Window:Refresh() end
        if ns.Bar then ns.Bar:Refresh() end
    end
end)

ns.On("LOOT_CLOSED", function()
    -- Split coin can arrive just after the window closes.
    local c = current
    C_Timer.After(1, function()
        if current == c then current = nil end
    end)
end)
