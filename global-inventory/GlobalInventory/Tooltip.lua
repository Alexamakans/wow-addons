-- Item tooltips: adds how many of the item the current group owns, with a line per
-- character. Lines come from Format.TooltipLines.
local _, ns = ...

local GREY = { 0.8, 0.8, 0.8 }
local GOLD = { 1, 0.82, 0 }

local function addLines(tooltip)
    if not (ns.settings and ns.settings.tooltips and ns.store) then return end
    local link, displayedID = ns.TooltipItemLink(tooltip)
    local itemID = link and C_Item.GetItemInfoInstant(link) or displayedID
    if not itemID then return end

    local total, entries = ns.store:Count(itemID, ns.group)
    local lines = ns.Format.TooltipLines(total, entries, ns.store, ns.guid, ns.Now())
    if #lines == 0 then return end
    if not ns.ModifierHeld(ns.settings.tooltipModifier) then
        return ns.AddModifierHint(tooltip, ns.settings.tooltipModifier)
    end
    for i, line in ipairs(lines) do
        local right = i == 1 and GOLD or GREY
        tooltip:AddDoubleLine(line[1], line[2], GREY[1], GREY[2], GREY[3], right[1], right[2], right[3])
    end
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, addLines)
ns.RefreshTooltipOnModifier(function() return ns.settings and ns.settings.tooltipModifier end)
