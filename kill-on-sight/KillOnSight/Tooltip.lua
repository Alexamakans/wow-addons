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

-- Long words in a reason are broken at this width so the tooltip doesn't cut them off.
local REASON_WIDTH = 200
local meter

local function addLines(tooltip)
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end
    if not tooltip.GetUnit then return end
    local _, unit = tooltip:GetUnit()
    if not unit or ns.IsSecret(unit) then return end
    local name = ns.Detect.UnitInfo(unit)
    if not name then return end
    local matches = ns.Store:Match(name)
    if not matches then return end

    -- One line per list: "KoS: reason (added 3 days ago)", naming whose list it is
    -- when it isn't yours. The game's own lines already show level, race and class.
    for _, m in ipairs(matches) do
        local e = m.entry
        local text = "KoS"
        if m.label then text = text .. " (" .. m.label .. ")" end
        if e.reason and e.reason ~= "" then
            if not meter then
                meter = UIParent:CreateFontString(nil, "ARTWORK", "GameTooltipText")
                meter:Hide()
            end
            text = text .. ": |cffffd0d0" .. ns.BreakLongWords(e.reason, REASON_WIDTH, meter) .. "|r"
        end
        if e.added then text = text .. " |cff999999(added " .. ns.Ago(GetServerTime() - e.added) .. ")|r" end
        tooltip:AddLine(text, 1, 0.125, 0.125, true)
    end
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, addLines)
end
