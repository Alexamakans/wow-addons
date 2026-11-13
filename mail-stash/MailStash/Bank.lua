-- "Withdraw requested" on the bank frame: takes out what the craft queue asked this
-- character to send, so Send requested can mail it. One move per BAG_UPDATE_DELAYED.
-- Every game call goes through Bank.api.
local _, ns = ...

local Bank = { button = nil, running = false, done = false, gen = 0 }

local FALLBACK_DELAY = 1 -- seconds to wait for a bag update before taking the next step anyway
local place -- anchors the button; defined with the button below
ns.Bank = Bank

Bank.api = {
    BankIDs = function()
        local ids = C_Bank and C_Bank.FetchPurchasedBankTabIDs and Enum and Enum.BankType
            and C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character)
        return ids or {}
    end,
    BankStacks = function()
        local stacks = {}
        for _, bag in ipairs(Bank.api.BankIDs()) do
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.itemID and not info.isLocked then
                    stacks[#stacks + 1] = { bag = bag, slot = slot, id = info.itemID, count = info.stackCount or 1 }
                end
            end
        end
        return stacks
    end,
    BagCounts = function()
        local counts = {}
        for _, bag in ipairs(ns.Bags.IDs()) do
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.itemID then counts[info.itemID] = (counts[info.itemID] or 0) + (info.stackCount or 1) end
            end
        end
        return counts
    end,
    -- Free slots in plain bags (the ones Bags.FreeSlot hands out).
    FreeSlots = function()
        local n = 0
        for _, bag in ipairs(ns.Bags.IDs()) do
            local free, family = C_Container.GetContainerNumFreeSlots(bag)
            if (family or 0) == 0 then n = n + (free or 0) end
        end
        return n
    end,
    After = function(seconds, fn) C_Timer.After(seconds, fn) end,
    Sends = function()
        local api = CraftPlannerAPI
        return api and api.Sends and api.Sends(UnitGUID and UnitGUID("player")) or {}
    end,
    -- What this character's own queue keeps in its bags.
    Needed = function()
        local api = CraftPlannerAPI
        return api and api.Needed and api.Needed(UnitGUID and UnitGUID("player")) or {}
    end,
    -- With the bank open, using a bank stack moves it to the bags.
    Use = function(bag, slot) C_Container.UseContainerItem(bag, slot) end,
    Split = function(bag, slot, count) C_Container.SplitContainerItem(bag, slot, count) end,
    PickupTo = function()
        local bag, slot = ns.Bags.FreeSlot()
        if not bag then
            ClearCursor()
            return false
        end
        C_Container.PickupContainerItem(bag, slot)
        return true
    end,
}

-- The moves for what's requested right now, the reason they fall short (or nil), and
-- whether anything requested sits in the bank at all.
function Bank.Plan()
    local api = Bank.api
    local sends = api.Sends()
    local inBank = false
    for _, s in ipairs(sends) do
        if (s.bank or 0) > 0 then inBank = true end
    end
    if not inBank then return {}, nil, false end
    local moves, reason = ns.Withdraw.Plan(api.BankStacks(), api.BagCounts(), sends, api.FreeSlots(), api.Needed())
    return moves, reason, true
end

local function total(moves)
    local n = 0
    for _, m in ipairs(moves) do n = n + m.count end
    return n
end

-- Updates the button's label, reason text and tooltip from the current plan. A failed
-- run's reason stays until the next attempt; "Withdrawn" stays until the bank closes.
function Bank.Refresh()
    local b = Bank.button
    if not b or Bank.running or Bank.done then return end
    local moves, reason, inBank = Bank.Plan()
    if not inBank then
        b:Hide()
        return
    end
    Bank.reason = Bank.failure or reason
    place(b)
    b:SetText(("Withdraw requested (%d)"):format(total(moves)))
    b:SetEnabled(#moves > 0)
    b.reasonText:SetText(Bank.reason or "")
    b:Show()
end

local function reset()
    Bank.running, Bank.done, Bank.failure, Bank.last = false, false, nil, nil
    Bank.gen = Bank.gen + 1
end

local function finish()
    Bank.running, Bank.done = false, true
    Bank.gen = Bank.gen + 1
    if Bank.button then
        Bank.button:SetText("Withdrawn")
        Bank.button:Disable()
        Bank.button.reasonText:SetText("")
    end
    Bank.reason = nil
end

-- Stops the run with a reason; pressing the button again retries.
local function fail(reason)
    Bank.running, Bank.failure = false, reason
    Bank.gen = Bank.gen + 1
    Bank.Refresh()
end

-- What's in the bank, as one number: unchanged after a move means the move did nothing.
local function bankTotal()
    local n = 0
    for _, s in ipairs(Bank.api.BankStacks()) do n = n + s.count + 1000000 end
    return n
end

local step
local function advance()
    Bank.gen = Bank.gen + 1
    local token = Bank.gen
    Bank.api.After(FALLBACK_DELAY, function()
        if token == Bank.gen and Bank.running then step() end
    end)
end

-- Plans again from the real bags and bank, takes the first move and waits for the bags
-- to answer (or the timer).
function step()
    local moves, reason = Bank.Plan()
    local m = moves[1]
    if not m then
        if reason then return fail(reason) end
        return finish()
    end
    local last = Bank.last
    if last and last.bag == m.bag and last.slot == m.slot and last.count == m.count and last.total == bankTotal() then
        -- One strike: the move may still be in flight (an unrelated bag update came first).
        if not last.waited then
            last.waited = true
            return advance()
        end
        local name = m.id and C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(m.id) or "the item"
        return fail("Couldn't move " .. name)
    end
    Bank.last = { bag = m.bag, slot = m.slot, count = m.count, total = bankTotal() }
    if m.split then
        Bank.api.Split(m.bag, m.slot, m.count)
        if not Bank.api.PickupTo() then return fail(ns.Withdraw.NO_SPACE) end
    else
        Bank.api.Use(m.bag, m.slot)
    end
    advance()
end

function Bank.Start()
    if Bank.running then return end
    local moves = Bank.Plan()
    if #moves == 0 then return end
    Bank.failure, Bank.last, Bank.running = nil, nil, true
    if Bank.button then Bank.button:Disable() end
    step()
end

function Bank.OnBagUpdate()
    if Bank.running then
        step()
    else
        Bank.Refresh()
    end
end

-- Sits in the bank's bottom bar, left of Blizzard's Deposit button
-- (BankPanel.AutoDepositFrame) when that is shown; Blizzard hides it where auto-deposit
-- isn't supported, so the button belongs to BankFrame and falls back to its bottom edge.
function place(b)
    local panel = BankFrame.BankPanel
    local bar = panel and panel.AutoDepositFrame
    local deposit = bar and bar.DepositButton
    b:ClearAllPoints()
    if deposit and bar:IsShown() and deposit:IsShown() then
        b:SetPoint("RIGHT", deposit, "LEFT", -6, 0)
    else
        b:SetPoint("BOTTOM", BankFrame, "BOTTOM", 0, 10)
    end
    b:SetFrameLevel(((bar and bar:IsShown() and bar) or panel or BankFrame):GetFrameLevel() + 5)
end

local function create()
    if Bank.button or not BankFrame then return Bank.button end
    local b = CreateFrame("Button", "MailStashWithdrawButton", BankFrame, "UIPanelButtonTemplate")
    b:SetSize(170, 22)
    b.reasonText = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.reasonText:SetPoint("TOP", b, "BOTTOM", 0, -2)
    b.reasonText:SetTextColor(1, 0.2, 0.2)
    b:SetScript("OnClick", Bank.Start)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Withdraw requested")
        GameTooltip:AddLine("Takes what your other characters' craft queues asked this character for out of the bank.", 1, 1, 1, true)
        if Bank.reason then GameTooltip:AddLine(Bank.reason, 1, 0.2, 0.2, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    Bank.button = b
    return b
end

ns.On("BANKFRAME_OPENED", function()
    reset()
    if create() then Bank.Refresh() end
end)
ns.On("BANKFRAME_CLOSED", function()
    reset()
    if Bank.button then Bank.button:Hide() end
end)
ns.On("BAG_UPDATE_DELAYED", function()
    if Bank.button and Bank.button:IsShown() then Bank.OnBagUpdate() end
end)
