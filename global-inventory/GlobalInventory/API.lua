-- The public API other addons read stock through: the global GlobalInventoryAPI.
local _, ns = ...

local API = {}
ns.API = API

local forgetListeners = {}

-- Tells OnForget listeners that guid's data was deleted.
function API.Forgot(guid)
    for _, fn in ipairs(forgetListeners) do fn(guid) end
end

-- Per-character holdings of itemID in group: { {guid, name, bags, bank, mail}, ... }, sorted by
-- name. Equipped copies are left out, and characters holding none are omitted.
function API.HoldingsFrom(store, itemID, group)
    local _, entries = store:Count(itemID, group)
    local out = {}
    for _, e in ipairs(entries) do
        local bags, bank, mail = e.bags or 0, e.bank or 0, e.mail or 0
        if bags + bank + mail > 0 then
            out[#out + 1] = { guid = e.guid, name = e.name, bags = bags, bank = bank, mail = mail }
        end
    end
    return out
end

-- Assigns the global. Run from OnLoaded, once ns.store exists.
function API.Install()
    GlobalInventoryAPI = {
        -- How many of itemID this character's group owns (equipped items are never
        -- counted). opts.excludeOwnBags leaves out this character's bags.
        Owned = function(itemID, opts)
            local bagsOf = opts and opts.excludeOwnBags and ns.guid or nil
            return ns.store:Owned(itemID, ns.group, bagsOf)
        end,

        -- { {guid, name, bags, bank, mail}, ... } for this group; see API.HoldingsFrom.
        Holdings = function(itemID)
            return API.HoldingsFrom(ns.store, itemID, ns.group)
        end,

        -- { {guid, name}, ... } for every character in this group, sorted by name.
        Characters = function()
            local out = {}
            for _, guid in ipairs(ns.store:Characters(ns.group)) do
                local rec = ns.store:Char(guid)
                out[#out + 1] = { guid = guid, name = ns.FullName(rec.name, rec.surname) }
            end
            return out
        end,

        OnChange = function(fn) ns.store:OnChange(fn) end,

        -- fn(guid) after the user forgets a character, so other addons can forget it too.
        OnForget = function(fn) forgetListeners[#forgetListeners + 1] = fn end,
    }
end

ns.OnLoaded(API.Install)
