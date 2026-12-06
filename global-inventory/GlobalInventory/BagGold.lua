-- Gold in Blizzard's bags: the trade group's total on the left of the money box, and
-- every character's gold when the money is hovered. Each bag frame with a money box
-- (the combined bags and the backpack) gets its own label and hooks.
local _, ns = ...

local labels, hooked = {}, {}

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
    GameTooltip:AddLine("Gold on " .. (GetRealmName() or "this realm") .. " (" .. (UnitFactionGroup("player") or "?") .. ")")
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

local function update(money)
    local label = labels[money]
    if not label then return end
    label:SetShown(ns.settings.bagGoldTotal and ns.store ~= nil)
    if label:IsShown() then
        label.Text:SetText("All: " .. GetMoneyString(ns.GroupGold(), true))
        label:SetWidth(label.Text:GetStringWidth())
    end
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
    local label = CreateFrame("Frame", nil, money)
    label:SetHeight(14)
    label:SetPoint("LEFT", money, "LEFT", 8, 0)
    label:EnableMouse(true)
    label.Text = label:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label.Text:SetPoint("LEFT")
    label:SetScript("OnEnter", function(self) ns.ShowGoldTooltip(self, "ANCHOR_TOPLEFT") end)
    label:SetScript("OnLeave", onLeave)
    labels[money] = label
    money:HookScript("OnShow", update)
end

function ns.RefreshBagGold()
    for _, money in ipairs(moneyFrames()) do
        hook(money)
        update(money)
    end
end

ns.OnLoaded(function() ns.RefreshBagGold() end)
ns.On("PLAYER_MONEY", function() ns.RefreshBagGold() end)
