-- Whether the world-cursor tooltip is a quest object you still need.
local _, ns = ...
local Detect = {}
ns.Detect = Detect

local QUEST_OBJECTIVE = 8 -- Enum.TooltipDataLineType.QuestObjective

local function readable(v)
    return type(v) == "string" and not ns.IsSecret(v)
end

-- An objective still to do: "2/12 Bundle of Wood" (2 < 12), or no count at all.
local function unfinished(text)
    local have, need = text:match("(%d+)%s*/%s*(%d+)")
    if not have then return true end
    return tonumber(have) < tonumber(need)
end

-- lines: C_TooltipInfo data lines ({ type, leftText }). name: the soft-interact
-- object's name. The first line has to be that name, so a tooltip for whatever
-- the mouse is over isn't taken for the object you're facing: then the answer
-- is nil (unknown) rather than false.
function Detect.IsQuestObject(lines, name)
    if type(lines) ~= "table" or not readable(name) then return nil end
    local first = lines[1]
    if not first or not readable(first.leftText) or first.leftText ~= name then return nil end
    for i = 2, #lines do
        local line = lines[i]
        if line.type == QUEST_OBJECTIVE and readable(line.leftText) and unfinished(line.leftText) then
            return true
        end
    end
    return false
end
