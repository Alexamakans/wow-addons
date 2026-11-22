-- Tag borders on Blizzard's bag slots, and the tag's line in item tooltips.
local _, ns = ...
local Bags = {}
ns.Bags = Bags

-- Blizzard's quest item border (TEXTURE_ITEM_QUEST_BORDER), placed as Blizzard places it
-- on bag slots (37x38 on a 37x37 button, from the top), desaturated and tinted in the
-- tag's colour. Above the quest border (OVERLAY 2), under ItemLock's padlock (OVERLAY 7).
local BORDER = "Interface\\ContainerFrame\\UI-Icon-QuestBorder"

local function makeBorder(button)
    local t = button:CreateTexture(nil, "OVERLAY", nil, 3)
    t:SetTexture(BORDER)
    t:SetDesaturated(true)
    t:SetPoint("TOPLEFT")
    t:SetPoint("BOTTOMRIGHT", 0, -1)
    return t
end

local function decorate(button)
    local tag = ns.settings and ns.settings.showBorders and ns.Tags:ItemTag(ns.BagSlots.ItemID(button))
    if tag and not button.ItemTagsBorder then button.ItemTagsBorder = makeBorder(button) end
    local border = button.ItemTagsBorder
    if not border then return end
    if tag then
        local r, g, b = ns.ParseColor(tag.color)
        border:SetVertexColor(r or 1, g or 1, b or 1)
    end
    border:SetShown(tag and true or false)
end

function Bags:Refresh()
    ns.BagSlots.Refresh()
end

ns.OnLoaded(function()
    ns.BagSlots.OnUpdate(decorate)
    ns.Tags:OnChange(function() Bags:Refresh() end)
    if TooltipDataProcessor then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if not (ns.settings and ns.settings.showTooltip) then return end
            local _, itemID = ns.TooltipItemLink(tooltip, data)
            local tag = itemID and ns.Tags:ItemTag(itemID)
            if tag then
                local r, g, b = ns.ParseColor(tag.color)
                tooltip:AddLine("Tag: " .. tag.name, r or 1, g or 1, b or 1)
            end
        end)
    end
end)
