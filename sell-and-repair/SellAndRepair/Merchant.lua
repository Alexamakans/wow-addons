-- The Sell junk button, just below the merchant window (its bottom row is full in both
-- of Blizzard's layouts), and a line saying what was sold and repaired.
local _, ns = ...
local Merchant = {}
ns.Merchant = Merchant

local button, result
local sold, repaired -- this visit's result texts

local function itemLabel(id)
    return ns.ItemName(id, function() Merchant:Refresh() end) or ("item " .. id)
end

local function showResult()
    local parts = {}
    if sold then parts[#parts + 1] = sold end
    if repaired then parts[#parts + 1] = repaired end
    result:SetText(table.concat(parts, "  "))
end

local function sell()
    if ns.Sell.Busy() then return end
    local list = ns.Junk.Current()
    if #list == 0 then return end
    button:Disable()
    button:SetText("Selling...")
    ns.Sell.Start(list, function(n, copper)
        sold = ("Sold %d item%s for %s"):format(n, n == 1 and "" or "s", ns.MoneyText(copper))
        showResult()
        Merchant:Refresh()
    end)
end

local function create()
    button = CreateFrame("Button", "SellAndRepairButton", MerchantFrame, "UIPanelButtonTemplate")
    button:SetSize(190, 24)
    button:SetPoint("TOPLEFT", MerchantFrame, "BOTTOMLEFT", 4, -2)
    result = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    result:SetPoint("LEFT", button, "RIGHT", 8, 0)
    button:SetScript("OnClick", sell)
    button:SetScript("OnEnter", function(self)
        local list, total = ns.Junk.Current()
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine("Sell junk")
        if #list == 0 then
            GameTooltip:AddLine("Nothing to sell: no greys or items with the sell tag.", 1, 1, 1, true)
        end
        for _, e in ipairs(list) do
            GameTooltip:AddDoubleLine(("%s x%d"):format(itemLabel(e.itemID), e.count), ns.MoneyText(e.value),
                1, 1, 1, 1, 1, 1)
        end
        if #list > 1 then GameTooltip:AddDoubleLine("Total", ns.MoneyText(total), 1, 0.82, 0, 1, 1, 1) end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function Merchant:Refresh()
    if not button or ns.Sell.Busy() then return end
    local list, total = ns.Junk.Current()
    if #list == 0 then
        button:SetText("No junk")
        button:Disable()
    else
        button:SetText(("Sell junk (%d): %s"):format(#list, ns.MoneyText(total)))
        button:Enable()
    end
end

ns.On("MERCHANT_SHOW", function()
    if not button then create() end
    sold, repaired = nil, nil
    if ns.settings.autoRepair then
        local cost, why, need = ns.Repair.Run()
        if cost then
            repaired = "Repaired for " .. ns.MoneyText(cost)
        elseif why == "money" then
            repaired = "Couldn't afford repairs (" .. ns.MoneyText(need) .. ")"
        end
    end
    showResult()
    Merchant:Refresh()
    if ns.settings.autoSell then sell() end
end)

ns.On("BAG_UPDATE_DELAYED", function() Merchant:Refresh() end)
ns.OnLoaded(function()
    if ns.TagSetting.Available() then ItemTagsAPI.OnChange(function() Merchant:Refresh() end) end
end)
