-- The public API other addons read stock through: the global GlobalInventoryAPI.
local _, ns = ...

local API = {}
ns.API = API

local forgetListeners = {}

-- Tells OnForget listeners that guid's data was deleted.
function API.Forgot(guid)
    for _, fn in ipairs(forgetListeners) do fn(guid) end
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

        OnChange = function(fn) ns.store:OnChange(fn) end,

        -- fn(guid) after the user forgets a character, so other addons can forget it too.
        OnForget = function(fn) forgetListeners[#forgetListeners + 1] = fn end,
    }
end

ns.OnLoaded(API.Install)
