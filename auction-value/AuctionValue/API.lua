-- The public API other addons read prices through: the global AuctionValueAPI.
-- Every function answers for the current realm+faction group and returns nil
-- when there is no data (or no group yet). Price, Current, Week and LastScan take
-- a last argument neutral: true answers for the realm's neutral auction house.
local _, ns = ...

local API = {}
ns.API = API

local listeners, pending = {}, false

-- Called after new data is recorded. Calls the OnChange listeners once, shortly
-- after, however many records came in between.
function API.Changed()
    if pending then return end
    pending = true
    C_Timer.After(0.5, function()
        pending = false
        for _, fn in ipairs(listeners) do fn() end
    end)
end

-- Shopping sources: addons register a function returning rows
-- { itemID, count, cost, available, note, fromStock }. The panel (ns.API
-- .ShoppingSources / OnShoppingChanged) redraws at most once per frame.
local sources, shopListeners, shopPending = {}, {}, false

function API.ShoppingSources() return sources end

function API.OnShoppingChanged(fn) shopListeners[#shopListeners + 1] = fn end

function API.ShoppingChanged()
    if shopPending then return end
    shopPending = true
    C_Timer.After(0, function()
        shopPending = false
        for _, fn in ipairs(shopListeners) do fn() end
    end)
end

-- Registers a source, or replaces the one with the same name (keeps its place).
local function shoppingSource(name, fn)
    for _, s in ipairs(sources) do
        if s.name == name then
            s.fn = fn
            API.ShoppingChanged()
            return
        end
    end
    sources[#sources + 1] = { name = name, fn = fn }
    API.ShoppingChanged()
end

-- Assigns the global. Run from OnLoaded, once ns.db exists.
function API.Install()
    local function key(k) return k ~= nil and tostring(k) or nil end

    AuctionValueAPI = {
        AH_CUT = 0.95,

        -- source: "curLow", "curMed", "curHigh", "weekLow", "weekMed" or "weekHigh".
        Price = function(k, source, neutral)
            local g = ns.MarketGroup(neutral)
            if not g or k == nil then return nil end
            return ns.AHPrice.Source(ns.db, g, key(k), source, ns.Now())
        end,

        -- The latest scan's entry (a table), "none" (the scan missed it) or nil.
        Current = function(k, neutral)
            local g = ns.MarketGroup(neutral)
            if not g or k == nil then return nil end
            return ns.db:Current(g, key(k))
        end,

        Week = function(k, neutral)
            local g = ns.MarketGroup(neutral)
            if not g or k == nil then return nil end
            return ns.db:Week(g, key(k), ns.Now())
        end,

        -- Time of the latest complete scan.
        LastScan = function(neutral)
            local g = ns.MarketGroup(neutral)
            local group = g and ns.db.data.groups[g]
            return group and group.lastScan
        end,

        VendorBuy = function(itemID)
            return itemID ~= nil and ns.db:Vendor(tonumber(itemID)) or nil
        end,

        -- The cheaper of the vendor price and the auction price from source.
        UnitCost = function(itemID, source)
            local g = ns.Group()
            if not g or itemID == nil then return nil end
            return ns.AHPrice.Unit(ns.db, g, tonumber(itemID), source, ns.Now())
        end,

        -- Copper to buy the cheapest count units of the latest scan, and how many
        -- units are listed. nil without a ladder or when keepLadders is off.
        CostFor = function(k, count)
            local g = ns.Group()
            if not g or k == nil or not count or not (ns.settings and ns.settings.keepLadders) then return nil end
            -- Ladder units from item searches are buyout / quantity: whole copper only.
            local cost, available = ns.db:CostFor(g, key(k), count)
            if cost then cost = math.floor(cost) end
            return cost, available
        end,

        -- The keys the latest data lists for the open auction house (your faction's when
        -- it's closed), leaving out items the latest scan missed, and whether that
        -- auction house is the neutral one.
        CurrentKeys = function()
            local g = ns.Scanner and ns.Scanner.OpenGroup() or ns.Group()
            if not g then return nil end
            local out = {}
            for _, k in ipairs(ns.db:Keys(g)) do
                if type(ns.db:Current(g, k)) == "table" then out[#out + 1] = k end
            end
            return out, g == ns.NeutralGroup()
        end,

        KeyFromLink = function(link) return ns.Key.FromLink(link) end,

        -- { l, m, h, q } of a list of { unit, qty } auction levels, computed the way a
        -- scan's prices are (quantity-weighted median and 75th percentile), or nil.
        Summarize = function(levels) return ns.Stats.Summarize(levels) end,

        OnChange = function(fn) listeners[#listeners + 1] = fn end,

        ShoppingSource = shoppingSource,
        ShoppingChanged = API.ShoppingChanged,
    }
end

ns.OnLoaded(API.Install)
