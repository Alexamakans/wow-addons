-- Settings. Shared helpers, events and settings loading are in Common.lua.
local _, ns = ...
ns.COLOR = "a335ee"

ns.DEFAULTS = {
    tooltips = true,         -- show in item tooltips
    tooltipModifier = "none", -- modifier that must be held to show prices
    breakdown = true,        -- list the materials under the value
    sellSource = "weekMed",  -- see ns.Price.SELL_SOURCES
    vendorWhenHigher = true, -- use the vendor price when it beats the AH price
    ahCut = true,            -- count AH prices after the AH cut
    learnMinExact = 0,       -- a typed value the slider can't show (0 = none); wins over learnMin
    learnMin = 10,           -- your own disenchants replace Classic odds from this many
    compareWith = "value",   -- ns.COMPARE_CHOICES: what the disenchant value is weighed against
    deSort = "profit",       -- auction house Disenchant tab order: "profit", "roi", "worst" or "best"
    deShowAll = false,       -- auction house Disenchant tab: also list what your skill can't disenchant
    disenchantTag = 0,       -- ItemTags tag for the Disenchant button (ns.TagSetting: 0 = named "DE", -1 = none)
}

ns.COMPARE_CHOICES = {
    { "value", "Item's sell price" },
    { "vendor", "Vendor price" },
    { "off", "Nothing" },
}

-- Disenchant value minus the item's price (copper; negative is a loss), or nil when
-- either is unknown.
function ns.Compare(value, price)
    if not value or not price then return nil end
    return value - price
end

ns.OnLoaded(function()
    DisenchantValueDB = DisenchantValueDB or {}
    DisenchantValueDB.learned = DisenchantValueDB.learned or {}
end)

-- Material prices from the Disenchant tab's Refresh: itemID -> { l, m, h, q } of its
-- auctions then. They beat the scan's prices until the next scan.
ns.liveMats = {}

-- What one of a material sells for under the sell options: from a refresh when there is
-- one (its low, median or high now, for the chosen source's kind), else the scan's.
function ns.MatPrice(itemID)
    local live, s = ns.liveMats[itemID], ns.settings
    if not live then return (ns.Price.Sell(itemID, s)) end
    return (ns.Price.PickSell(s.sellSource, s.vendorWhenHigher, s.ahCut, ns.Price.VendorSell(itemID),
        function(field) return ns.LiveField(live, field) end))
end

-- The slider's value for a typed number: rounded to tens, 10 to 1000.
function ns.SliderLearnMin(n)
    return math.max(10, math.min(1000, math.floor(n / 10 + 0.5) * 10))
end

-- How many disenchants of a kind before your own odds are used.
function ns.LearnMin()
    local s = ns.settings
    if s.learnMinExact and s.learnMinExact > 0 then return s.learnMinExact end
    return s.learnMin
end

-- The bracket (ns.DE_BRACKETS id) of a weapon or armour of this class, quality and item level.
local function bracketFor(class, quality, level)
    for bid, b in pairs(ns.DE_BRACKETS) do
        if b.class == class and b.quality == quality and b.minLevel <= level and level <= b.maxLevel then
            return bid
        end
    end
end

-- The bracket (ns.DE_BRACKETS id) a disenchantable item belongs to, or nil. Read live from the
-- client's item info like the generator reads the game data: weapon or armour, green to epic,
-- item level 5 or more. Live because many items are missing from Forever's ItemSparse (Cadet
-- Vest of the Wolf, 9765) and the server's item can differ from it. Only the never-disenchant
-- flag (ns.DE_NEVER) has no live source. Until the client has loaded the item, the generated
-- ns.DE_ITEMS answers. A loaded item's answer is remembered (false: never disenchantable), as
-- the Disenchant tab asks for every scanned item on each redraw.
local judged = {}
function ns.BracketOf(itemID)
    if not itemID or (ns.DE_NEVER and ns.DE_NEVER[itemID]) then return nil end
    local known = judged[itemID]
    if known ~= nil then return known or nil end
    local class = C_Item and select(6, C_Item.GetItemInfoInstant(itemID))
    if not class then return ns.DE_ITEMS[itemID] end
    if class ~= 2 and class ~= 4 then
        judged[itemID] = false
        return nil
    end
    local quality, level = select(3, C_Item.GetItemInfo(itemID))
    if not (quality and level) then return ns.DE_ITEMS[itemID] end
    judged[itemID] = quality >= 2 and quality <= 4 and level >= 5 and bracketFor(class, quality, level) or false
    return judged[itemID] or nil
end

local function byChance(a, b)
    if a.chance ~= b.chance then return a.chance > b.chance end
    return a.itemID < b.itemID
end

-- What a bracket gives: { { chance, itemID, min, max, avg }, ... }, most likely first,
-- then "classic" or "learned" and, when learned, how many disenchants it is from.
-- learned is DisenchantValueDB.learned (may be nil); it is used from learnMin disenchants.
function ns.Outcomes(bracketID, learned, learnMin)
    local mine = learned and learned[bracketID]
    local out = {}
    if mine and mine.n >= learnMin then
        for itemID, d in pairs(mine.drops) do
            out[#out + 1] = { chance = d.times / mine.n, itemID = itemID, min = d.lo, max = d.hi,
                avg = d.total / d.times }
        end
        table.sort(out, byChance)
        return out, "learned", mine.n
    end
    local b = ns.DE_BRACKETS[bracketID]
    local rows = b and ns.ODDS[b.class] and ns.ODDS[b.class][b.quality] and ns.ODDS[b.class][b.quality][b.minLevel]
    for _, r in ipairs(rows or {}) do
        out[#out + 1] = { chance = r[1], itemID = r[2], min = r[3], max = r[4], avg = (r[3] + r[4]) / 2 }
    end
    table.sort(out, byChance)
    return out, "classic"
end

-- Expected copper of one disenchant. priceOf(itemID) gives copper or nil. An unpriced
-- material counts 0 and makes the value partial; with no prices at all the value is nil.
function ns.ExpectedValue(outcomes, priceOf)
    local sum, partial, any = 0, false, false
    for _, o in ipairs(outcomes) do
        local price = priceOf(o.itemID)
        if price then
            any = true
            sum = sum + o.chance * o.avg * price
        else
            partial = true
        end
    end
    if not any then return nil end
    return math.floor(sum), partial
end

-- The least and most copper one disenchant can give: the smallest and largest amount of a
-- material at its price, as a disenchant gives one material (Classic's rule; learned odds are
-- read the same way). An unpriced material counts 0 like in ns.ExpectedValue, so the least
-- is then 0; with no prices at all both are nil.
function ns.ValueRange(outcomes, priceOf)
    local lo, hi
    for _, o in ipairs(outcomes) do
        local price = priceOf(o.itemID)
        local least, most = price and math.floor(o.min * price) or 0, price and math.floor(o.max * price)
        if not lo or least < lo then lo = least end
        if most and (not hi or most > hi) then hi = most end
    end
    if not hi then return nil end
    return lo, hi
end

-- Adds one disenchant to learned; drops = { [itemID] = quantity }.
function ns.Record(learned, bracketID, drops)
    local b = learned[bracketID]
    if not b then
        b = { n = 0, drops = {} }
        learned[bracketID] = b
    end
    b.n = b.n + 1
    for itemID, quantity in pairs(drops) do
        local d = b.drops[itemID]
        if not d then
            d = { times = 0, total = 0, lo = quantity, hi = quantity }
            b.drops[itemID] = d
        end
        d.times = d.times + 1
        d.total = d.total + quantity
        if quantity < d.lo then d.lo = quantity end
        if quantity > d.hi then d.hi = quantity end
    end
end
