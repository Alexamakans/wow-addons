-- Enemy player tooltips: your kills, deaths and assists against them, and when and where you last fought.
local _, ns = ...
ns.Tooltip = ns.Tooltip or {}

-- The two lines for a tally; a missing or secret zone is left out.
function ns.Tooltip.Lines(tally, now)
    local line1 = "K/D/A: " .. (tally.kills or 0) .. "/" .. (tally.deaths or 0) .. "/" .. (tally.assists or 0)
    local line2 = "Last fought " .. ns.Ago(now - (tally.lastFought or now))
    local zone = tally.lastZone
    if zone and zone ~= "<secret>" and zone ~= "" then line2 = line2 .. ", " .. zone end
    return line1, line2
end

local function addLines(tooltip)
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end
    if not tooltip.GetUnit then return end
    local _, unit = tooltip:GetUnit()
    if not unit or ns.IsSecret(unit) then return end
    local guid = UnitGUID(unit)
    if not guid or ns.IsSecret(guid) then return end
    local group = ns.Group()
    local tallies = group and ns.db and ns.db.tallies and ns.db.tallies[group]
    local tally = tallies and tallies[guid]
    if not tally then return end
    local line1, line2 = ns.Tooltip.Lines(tally, GetServerTime())
    tooltip:AddLine(line1, 1, 1, 1)
    tooltip:AddLine(line2, 0.6, 0.6, 0.6)
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, addLines)
end
