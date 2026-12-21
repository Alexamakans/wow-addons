-- Selling a list from Junk.Current one item at a time, and repairing.
local _, ns = ...
local Sell = {}
ns.Sell = Sell
local Repair = {}
ns.Repair = Repair

local GAP = 0.2 -- seconds between sales

-- Whether a bag slot (a fresh GetContainerItemInfo result) still holds the entry that
-- was picked: same item, same count, not picked up. Anything else is left alone.
function Sell.StillThere(entry, info)
    return info ~= nil and info.itemID == entry.itemID and info.stackCount == entry.count
        and info.isLocked == false
end

local ticker, done, stop

function Sell.Busy()
    return ticker ~= nil
end

local function finish(sold, copper)
    if ticker then ticker:Cancel() end
    ticker = nil
    local fn = done
    done = nil
    if fn then fn(sold, copper) end
end

-- Sells each entry of list in turn (GAP apart), skipping slots that changed. Stops when
-- the merchant closes. onDone(soldCount, copper) once it ends.
function Sell.Start(list, onDone)
    if ticker or #list == 0 then return end
    done = onDone
    local i, sold, copper = 0, 0, 0
    stop = function() finish(sold, copper) end
    ticker = C_Timer.NewTicker(GAP, function()
        -- Away from a merchant, using an item would equip or use it instead of selling it.
        if not (MerchantFrame and MerchantFrame:IsShown()) then return stop() end
        i = i + 1
        local entry = list[i]
        if not entry then return finish(sold, copper) end
        local info = C_Container.GetContainerItemInfo(entry.bag, entry.slot)
        if Sell.StillThere(entry, info) then
            C_Container.UseContainerItem(entry.bag, entry.slot)
            sold = sold + 1
            copper = copper + entry.value
        end
        if i >= #list then finish(sold, copper) end
    end)
end

function Sell.Stop()
    if ticker then stop() end
end

ns.On("MERCHANT_CLOSED", Sell.Stop)

-- Repairs everything with your own money. Returns the cost, or nil and why not:
-- "cant" (this merchant doesn't repair), "none" (nothing to repair), "money" (with the cost).
function Repair.Run()
    if not CanMerchantRepair() then return nil, "cant" end
    local cost, canRepair = GetRepairAllCost()
    if not canRepair or not cost or cost <= 0 then return nil, "none" end
    if GetMoney() < cost then return nil, "money", cost end
    RepairAllItems()
    return cost
end
