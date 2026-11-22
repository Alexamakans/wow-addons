-- Tag borders on Blizzard's bag slots, and the tag's line in item tooltips.
local _, ns = ...
local Bags = {}
ns.Bags = Bags

local EDGE = 2

-- Four solid textures forming an edge inside the button, under ItemLock's padlock
-- (OVERLAY sublevel 7).
local function makeBorder(button)
    local edges = {}
    for i = 1, 4 do
        local t = button:CreateTexture(nil, "OVERLAY", nil, 6)
        t:SetColorTexture(1, 1, 1, 1)
        edges[i] = t
    end
    local top, bottom, left, right = edges[1], edges[2], edges[3], edges[4]
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(EDGE)
    bottom:SetPoint("BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT"); bottom:SetHeight(EDGE)
    left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(EDGE)
    right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT"); right:SetWidth(EDGE)
    return edges
end

local function decorate(button)
    local tag = ns.settings and ns.settings.showBorders and ns.Tags:ItemTag(ns.BagSlots.ItemID(button))
    if tag and not button.ItemTagsBorder then button.ItemTagsBorder = makeBorder(button) end
    local edges = button.ItemTagsBorder
    if not edges then return end
    local r, g, b = 1, 1, 1
    if tag then r, g, b = ns.ParseColor(tag.color) end
    for _, t in ipairs(edges) do
        if tag then t:SetColorTexture(r or 1, g or 1, b or 1, 1) end
        t:SetShown(tag and true or false)
    end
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
