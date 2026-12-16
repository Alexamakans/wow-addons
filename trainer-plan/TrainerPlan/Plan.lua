-- Answers "what can I train, and when" from the saved trainer data, and
-- announces new spells on level up.
local _, ns = ...
local Plan = {}
ns.Plan = Plan

local LEVELS_AHEAD = 6 -- levels with something to train shown by /trainer

-- Whether `race` is taught a spell. A race that has visited the trainer knows
-- for sure. For one that hasn't, a spell some visiting races were taught and
-- others not is race-only, so only spells every visiting race was taught show.
-- With a single visiting race there's nothing to compare, so its racial
-- spells show for everyone until another race visits.
function Plan.TaughtTo(s, race, visitedRaces)
    if not s.races then return true end -- saved by an older version
    if visitedRaces[race] then return s.races[race] == true end
    for r in pairs(visitedRaces) do
        if not s.races[r] then return false end
    end
    return true
end

-- Whether a character of your class and race has visited the trainer.
function Plan.RaceVisited()
    local entry = ns.data[ns.Class()]
    return entry ~= nil and entry.visitedRaces ~= nil and entry.visitedRaces[ns.Race()] == true
end

-- Saved services your class and race are taught, sorted by level, name,
-- rank. nil if the class trainer hasn't been visited yet.
function Plan.Services()
    local entry = ns.data[ns.Class()]
    if not entry then return nil end
    local race, visited = ns.Race(), entry.visitedRaces or {}
    local list = {}
    for _, s in pairs(entry.services) do
        if Plan.TaughtTo(s, race, visited) then list[#list + 1] = s end
    end
    table.sort(list, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        if a.name ~= b.name then return a.name < b.name end
        return (a.rank or "") < (b.rank or "")
    end)
    return list
end

local function rankNumber(s)
    return tonumber((s.rank or ""):match("(%d+)"))
end

local function knownByID(s)
    if not s.spellID then return nil end
    return C_SpellBook.IsSpellKnown(s.spellID) and true or false
end

-- true / false, or nil when it can't be told (no spell ID was saved).
-- Learning a higher rank replaces the lower ones in the spellbook, so a rank
-- also counts as known when a higher rank of the same spell is.
function Plan.IsKnown(s)
    local known = knownByID(s)
    if known then return true end
    local rank = rankNumber(s)
    local entry = rank and ns.data[ns.Class()]
    if entry then
        for _, other in pairs(entry.services) do
            if other.name == s.name and (rankNumber(other) or 0) > rank and knownByID(other) then
                return true
            end
        end
    end
    return known
end

function Plan.Label(s)
    return s.rank and ("%s (%s)"):format(s.name, s.rank) or s.name
end

local money = function(copper) return ns.CostText(copper) end

-- "Frostbolt (Rank 2), Frost Armor (Rank 2) — 1s 80c". Known spells are grey.
function Plan.Line(list)
    local labels, cost = {}, 0
    for _, s in ipairs(list) do
        if Plan.IsKnown(s) then
            labels[#labels + 1] = "|cff808080" .. Plan.Label(s) .. "|r"
        else
            labels[#labels + 1] = Plan.Label(s)
            cost = cost + s.cost
        end
    end
    return table.concat(labels, ", ") .. " — " .. money(cost)
end

-- Services grouped by level within [from, to]: ordered list of { level, services }.
function Plan.ByLevel(services, from, to, includeKnown)
    local groups, byLevel = {}, {}
    for _, s in ipairs(services) do
        if s.level >= from and s.level <= to and (includeKnown or not Plan.IsKnown(s)) then
            local g = byLevel[s.level]
            if not g then
                g = { level = s.level, services = {} }
                byLevel[s.level] = g
                groups[#groups + 1] = g
            end
            table.insert(g.services, s)
        end
    end
    return groups
end

-- Spells at or below your level that you don't know yet. Spells without a
-- saved spell ID are left out, since it can't be told whether you know them,
-- and so are spells whose level is unknown (0: only characters who already
-- knew the spell have visited, and the trainer doesn't say then).
function Plan.TrainNow(services, level)
    local list = {}
    for _, s in ipairs(services) do
        if s.level > 0 and s.level <= level and Plan.IsKnown(s) == false then list[#list + 1] = s end
    end
    return list
end

-- The next level above yours with spells you don't know, and those spells.
-- nil when the trainer has nothing more for you.
function Plan.NextLevel(services, level)
    local groups = Plan.ByLevel(services, level + 1, math.huge, false)
    if #groups == 0 then return nil end
    return groups[1].level, groups[1].services
end

-- Chat lines for /trainer: what you can train now, then the next levels.
function Plan.Summary(level)
    local services = Plan.Services()
    if not services then return nil end
    local lines = {}
    local now = Plan.TrainNow(services, level)
    if #now > 0 then
        lines[#lines + 1] = "|cff7fd47fTrain now:|r " .. Plan.Line(now)
    end
    local groups = Plan.ByLevel(services, level + 1, math.huge, false)
    for i = 1, math.min(LEVELS_AHEAD, #groups) do
        local g = groups[i]
        lines[#lines + 1] = ("|cffffd27fLevel %d:|r %s"):format(g.level, Plan.Line(g.services))
    end
    if #lines == 0 then lines[1] = "nothing left to learn from your trainer." end
    if not Plan.RaceVisited() then
        lines[#lines + 1] = "|cff808080Your race hasn't visited this trainer yet; racial spells may be missing or wrong until you do.|r"
    end
    return lines
end

-- Chat lines for every level in [from, to], known spells included.
function Plan.Levels(from, to)
    local services = Plan.Services()
    if not services then return nil end
    local lines = {}
    for _, g in ipairs(Plan.ByLevel(services, from, to, true)) do
        local label = g.level > 0 and ("Level %d"):format(g.level) or "Level unknown"
        lines[#lines + 1] = ("|cffffd27f%s:|r %s"):format(label, Plan.Line(g.services))
    end
    if #lines == 0 then lines[1] = "your trainer teaches nothing at that level." end
    return lines
end

-- Status as a trainer would show it to you: "available" (you can learn it
-- now), "unavailable" (level too low) or "used" (already known).
function Plan.Status(s, level)
    if Plan.IsKnown(s) then return "used" end
    if s.level > level then return "unavailable" end
    return "available"
end

-- Count and total cost of the selected services (set of ns.Key). Spells you
-- already know cost nothing.
function Plan.SelectedTotal(selected)
    local count, cost = 0, 0
    for _, s in ipairs(Plan.Services() or {}) do
        if selected[ns.Key(s)] then
            count = count + 1
            if not Plan.IsKnown(s) then cost = cost + s.cost end
        end
    end
    return count, cost
end

local STATUS_SETTING ={ available = "showAvailable", unavailable = "showUnavailable", used = "showKnown" }

-- Rows for the trainer window: { service, status } for the statuses the
-- filters show, in trainer order (level, name, rank). nil without data.
function Plan.Rows(level, filters)
    local services = Plan.Services()
    if not services then return nil end
    local rows = {}
    for _, s in ipairs(services) do
        local status = Plan.Status(s, level)
        if filters[STATUS_SETTING[status]] then rows[#rows + 1] = { service = s, status = status } end
    end
    return rows
end

ns.On("PLAYER_LEVEL_UP", function(level)
    if not ns.settings.announce or ns.IsSecret(level) then return end
    local services = Plan.Services()
    if not services then return end
    local groups = Plan.ByLevel(services, level, level, false)
    if #groups > 0 then
        ns.Print(("new at your trainer at level %d: %s"):format(level, Plan.Line(groups[1].services)))
    end
end)
