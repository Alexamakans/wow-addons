-- Unit tooltip: who tagged a player, why, and where they were last seen.
local _, ns = ...

-- text in the class's colour; plain when the class is unknown.
function ns.ClassColored(text, class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return ("|cff%02x%02x%02x%s|r"):format(c.r * 255, c.g * 255, c.b * 255, text) end
    return text
end

local function classText(class)
    if not class then return nil end
    local names = LOCALIZED_CLASS_NAMES_MALE
    return ns.ClassColored(names and names[class] or class, class)
end

-- "Lv 60 Night Elf Warrior" (class coloured). Level -1 (too high to show) is "??";
-- an unknown level is left out, and nothing known at all gives "".
function ns.InfoText(level, class, race)
    local parts = {}
    if level then parts[1] = "Lv " .. (level > 0 and level or "??") end
    if race then parts[#parts + 1] = (race:gsub("(%l)(%u)", "%1 %2")) end
    local c = classText(class)
    if c then parts[#parts + 1] = c end
    return table.concat(parts, " ")
end

local function addLines(tooltip)
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end
    if not tooltip.GetUnit then return end
    local _, unit = tooltip:GetUnit()
    if not unit or ns.IsSecret(unit) then return end
    local name = ns.Detect.UnitInfo(unit)
    if not name then return end
    local matches = ns.Store:Match(name)
    if not matches then return end

    tooltip:AddLine("Kill on sight", 1, 0.125, 0.125)
    for _, m in ipairs(matches) do
        local e = m.entry
        tooltip:AddLine((m.label or "You") .. ": " .. ((e.reason and e.reason ~= "") and e.reason or "no reason"), 1, 0.82, 0.82, true)
        if e.added then tooltip:AddLine("added " .. date("%Y-%m-%d", e.added), 0.7, 0.7, 0.7) end
    end

    local level, class, race = ns.Store:Info(name)
    local info = ns.InfoText(level, class, race)
    if info ~= "" then tooltip:AddLine(info, 0.9, 0.9, 0.9) end

    local s = ns.Store:Sighting(name)
    if s and s.time then
        local text = "Last seen: " .. (s.zone or "?") .. ", " .. ns.Ago(GetServerTime() - s.time)
        if s.by then text = text .. " by " .. s.by end
        tooltip:AddLine(text, 0.7, 0.7, 0.7)
    end
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, addLines)
end
