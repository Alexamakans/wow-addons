-- State: the live craft-queue needs. Feeds Needs.Compute from the game (queues, recipes,
-- holdings, prices), keeps the last result, and publishes CraftPlannerAPI for other addons.
local _, ns = ...

local State = {}
ns.State = State

local DEBOUNCE = 0.5
local function newEmpty()
    return { entries = {}, crafts = {}, collect = {}, requests = {}, sends = {}, buys = {}, items = {}, fromBags = {} }
end

local result
local listeners = {}
local pending = false

local function myGuid() return UnitGUID("player") end

-- Holdings in GlobalInventoryAPI's shape; without it, only this character's bags.
local function holdings(itemID)
    if GlobalInventoryAPI and GlobalInventoryAPI.Holdings then
        return GlobalInventoryAPI.Holdings(itemID)
    end
    return { { guid = myGuid(), bags = C_Item.GetItemCount(itemID) or 0, bank = 0, mail = 0 } }
end

local function unit(itemID, n)
    return ns.Price.Buy(itemID, ns.settings.buySource, n)
end

local function costFor(itemID, n)
    return AuctionValueAPI and AuctionValueAPI.CostFor and AuctionValueAPI.CostFor(itemID, n)
end

-- A Plan ctx relative to the queue's owner: "mine" and the crafter GUID are the owner's.
local function ctxFor(owner)
    return {
        buy = unit,
        costFor = costFor,
        have = function(id)
            for _, h in ipairs(holdings(id) or {}) do
                if h.guid == owner then return h.bags or 0 end
            end
            return 0
        end,
        recipeFor = function(id)
            return ns.recipes:For(id, ns.Group(), owner, function(g) return ns.queue:IsUsable(g, UnitGUID("player")) end)
        end,
        isCraft = function(id) return ns.recipes:IsCraft(id) end,
    }
end

-- A character's "First Last": GlobalInventory's name when it has one, else the recipe store's.
local function nameOf(guid)
    if GlobalInventoryAPI and GlobalInventoryAPI.Characters then
        for _, c in ipairs(GlobalInventoryAPI.Characters() or {}) do
            if c.guid == guid then return c.name end
        end
    end
    local c = ns.recipes and ns.recipes:Chars()[guid]
    return c and c.name
end
State.NameOf = nameOf

local function compute()
    return ns.Needs.Compute({
        queues = ns.queue:All(ns.Group() or "", ns.recipes:Chars()), -- no group yet: nothing
        recipe = function(recipeID) return ns.recipes.data.recipes[recipeID] end,
        ctxFor = ctxFor,
        holdings = holdings,
        usable = function(guid) return ns.queue:IsUsable(guid, UnitGUID("player")) end,
        unit = unit,
        costFor = costFor,
        nameOf = nameOf,
    })
end

function State.Result() return result end

-- Whether an item can't be mailed: it binds when picked up, or is a quest item
-- (Enum.ItemBind OnAcquire = 1, Quest = 4). nil until the item's data has loaded;
-- onLoaded (a stable redraw function) runs then.
function State.Soulbound(itemID, onLoaded)
    ns.ItemName(itemID, onLoaded)
    local bindType = select(14, C_Item.GetItemInfo(itemID))
    if bindType == nil then return nil end
    return bindType == 1 or bindType == 4
end

-- This character's auction house shopping list (Needs.ShoppingList).
function State.ShoppingList(onLoaded)
    if not result then return {} end
    return ns.Needs.ShoppingList(result, myGuid(), function(id) return State.Soulbound(id, onLoaded) end)
end

function State.Mine()
    return result and result.byChar[myGuid()] or newEmpty()
end

function State.OnChange(fn) listeners[#listeners + 1] = fn end

local function fire()
    local report = geterrorhandler and geterrorhandler() or error
    for _, fn in ipairs(listeners) do xpcall(fn, report) end
end

-- Debounced; does nothing until the saved data (and so ns.queue) is loaded.
function State.Recompute()
    if pending or not ns.queue then return end
    pending = true
    C_Timer.After(DEBOUNCE, function()
        pending = false
        if not ns.queue then return end
        result = compute()
        ns.Requests.Changed("Craft queue")
        fire()
    end)
end

-- Published API -----------------------------------------------------------------------

local function api()
    CraftPlannerAPI = {
        -- { [itemID] = count }: what guid's own queue takes from guid's bags (for a mailer's keep).
        Needed = function(guid)
            local c = result and result.byChar[guid]
            return c and c.fromBags or {}
        end,
        -- guid's outgoing sends, each with toName.
        Sends = function(guid)
            local c = result and result.byChar[guid]
            local list = c and c.sends or {}
            for _, row in ipairs(list) do row.toName = nameOf(row.to) end
            return list
        end,
        OnChange = State.OnChange,
        -- Full names of this realm and faction's characters who know recipeID, this
        -- character first; nil if none (or recipes aren't loaded yet).
        Knows = function(recipeID)
            if not ns.recipes then return nil end
            return ns.recipes:Knowers(recipeID, ns.Group(), myGuid())
        end,
        -- Queues `count` crafts of recipeID for this character, like the "Add to queue" row.
        -- craftItems (optional): item IDs to switch to "craft" (the reagent toggle), so the
        -- queue crafts them instead of buying them. info (optional, as in Recipes:Record):
        -- the recipe itself, for one no character here has learned yet.
        Enqueue = function(recipeID, count, craftItems, info)
            if not (ns.queue and recipeID and count and count > 0) then return false end
            if info then ns.recipes:Remember(recipeID, info) end
            for _, itemID in ipairs(craftItems or {}) do ns.recipes:SetCraft(itemID, true) end
            ns.queue:Add(myGuid(), recipeID, math.floor(count), time())
            ns.Refresh()
            return true
        end,
    }
end

-- Count a finished craft against the queue. Assumes the cast's spell ID is the recipeID
-- (to verify in game; otherwise use TRADE_SKILL_ITEM_CRAFTED_RESULT's data).
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unitToken, _, spellID)
    if unitToken ~= "player" or not ns.queue then return end
    if not spellID or ns.IsSecret(spellID) then return end
    local me = myGuid()
    for _, e in ipairs(ns.queue:Entries(me)) do
        if e.recipeID == spellID then
            ns.queue:Crafted(me, spellID, 1)
            ns.Refresh()
            return
        end
    end
end)

ns.OnRefresh(State.Recompute)

ns.OnLoaded(function()
    api()
    ns.Requests.Register("Craft queue", 10, function() return ns.Needs.Requests(result, nameOf) end)
    if GlobalInventoryAPI and GlobalInventoryAPI.OnChange then GlobalInventoryAPI.OnChange(State.Recompute) end
    if AuctionValueAPI and AuctionValueAPI.OnChange then AuctionValueAPI.OnChange(State.Recompute) end
    State.Recompute()
end)
