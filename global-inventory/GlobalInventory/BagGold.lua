-- Gold in Blizzard's bags: hovering the money lists every character's gold in the trade
-- group and their total. Each bag frame with a money box (the combined bags and the
-- backpack) gets its own hooks.
local _, ns = ...

local hooked = {}

-- The trade group's gold, A to Z, with this character's taken from GetMoney(): the
-- saved figure only updates on the next scan.
function ns.GroupGold()
    local total, list = ns.store:Gold(ns.group)
    local live = GetMoney()
    for _, entry in ipairs(list) do
        if entry.guid == ns.guid then
            total = total - entry.gold + live
            entry.gold = live
        end
    end
    return total, list
end

-- Fills GameTooltip with every character's gold and the total.
function ns.ShowGoldTooltip(owner, anchor)
    local total, list = ns.GroupGold()
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_TOP")
    GameTooltip:AddLine("Gold, " .. (UnitFactionGroup("player") or "all characters"))
    for _, entry in ipairs(list) do
        local c = entry.guid == ns.guid and 1 or 0.8
        GameTooltip:AddDoubleLine(entry.name, GetMoneyString(entry.gold, true), c, c, c, 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Total", GetMoneyString(total, true), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:Show()
end

local function onEnter(self)
    if not ns.settings.bagGoldTooltip or not ns.store then return end
    ns.ShowGoldTooltip(self, "ANCHOR_TOPRIGHT")
end

local function onLeave(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function moneyFrames()
    local out = {}
    for _, frame in ipairs(ns.BagSlots.Frames()) do
        if frame.MoneyFrame then out[#out + 1] = frame.MoneyFrame end
    end
    return out
end

local function hook(money)
    if hooked[money] then return end
    hooked[money] = true
    for _, key in ipairs({ "GoldButton", "SilverButton", "CopperButton" }) do
        local button = money[key]
        if button then
            button:HookScript("OnEnter", onEnter)
            button:HookScript("OnLeave", onLeave)
        end
    end
end

function ns.RefreshBagGold()
    for _, money in ipairs(moneyFrames()) do
        hook(money)
    end
end

-- Bag frames exist once the game's UI has loaded, before any addon's settings.
ns.OnLoaded(function() ns.RefreshBagGold() end)
