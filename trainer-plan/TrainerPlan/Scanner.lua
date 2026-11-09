-- Reads everything a class trainer teaches, including spells you're too low
-- level for and spells you already know, and saves it for your class.
--
-- The trainer list is filtered by the trainer window's filters (available /
-- unavailable / used). They are all switched on for the scan and put back
-- afterwards.
--
-- Some spells are only taught to some races, so each spell records which
-- races the trainer listed it for. A visit updates the spells it lists, adds
-- new ones, and takes your race off spells it no longer lists; a spell no
-- race is taught any more is deleted. That way game updates that remove or
-- rename spells clean up without losing other races' spells.
local _, ns = ...
local Scanner = {}
ns.Scanner = Scanner

local FILTERS = { "available", "unavailable", "used" }
local SCAN_DELAY = 0.3 -- the list fills in just after TRAINER_SHOW
local MAX_TRIES = 5

-- Spell ID for a trainer service from its tooltip data, when the tooltip is
-- for a spell of the same name. nil otherwise.
local function spellIDFor(index, name)
    if not (C_TooltipInfo and C_TooltipInfo.GetTrainerService) then return nil end
    local data = C_TooltipInfo.GetTrainerService(index)
    local id = data and data.id
    if not id or ns.IsSecret(id) or type(id) ~= "number" then return nil end
    if C_Spell.GetSpellName(id) ~= name then return nil end
    return id
end

function Scanner.IsGeneralTrainer()
    if IsTradeskillTrainer() then return false end
    return C_Trainer.GetTrainerType() == Enum.TrainerType.General
end

-- Weapon masters are "general" trainers too. They teach weapon skills, which
-- have no ranks; a class trainer teaches spells in ranks ("Rank 2").
function Scanner.IsClassTrainerList(services)
    for _, s in pairs(services) do
        if s.rank then return true end
    end
    return false
end

-- Every service the open trainer lists: { name, rank, icon, level, cost, spellID }.
function Scanner.ReadServices()
    local restore = {}
    for _, filter in ipairs(FILTERS) do
        if not GetTrainerServiceTypeFilter(filter) then
            restore[#restore + 1] = filter
            SetTrainerServiceTypeFilter(filter, true)
        end
    end

    local services = {}
    local step = GetTrainerServiceStepIndex and GetTrainerServiceStepIndex()
    for i = 1, GetNumTrainerServices() do
        local name, kind, icon, level, rank = GetTrainerServiceInfo(i)
        if name and not ns.IsSecret(name) and kind ~= "header" and i ~= step then
            services[#services + 1] = {
                name = name,
                rank = (rank and rank ~= "") and rank or nil,
                icon = icon,
                level = level or 1,
                cost = GetTrainerServiceCost(i) or 0,
                spellID = spellIDFor(i, name),
            }
        end
    end

    for _, filter in ipairs(restore) do SetTrainerServiceTypeFilter(filter, false) end
    return services
end

-- Merge what a character of `race` saw into the saved data for a class.
-- Returns how many spells were added and how many removed.
function Scanner.Save(class, race, services)
    local entry = ns.data[class] or { services = {} }
    ns.data[class] = entry
    entry.visitedRaces = entry.visitedRaces or {}
    entry.visitedRaces[race] = true

    local seen, added, removed = {}, 0, 0
    for _, s in ipairs(services) do
        local k = ns.Key(s)
        local old = entry.services[k]
        if not old then added = added + 1 end
        -- Keep a known spell ID if this scan couldn't read one.
        s.spellID = s.spellID or (old and old.spellID)
        -- The trainer reports level 0 for spells the visitor already knows;
        -- keep the level an earlier visit saw.
        if s.level == 0 and old and old.level and old.level > 0 then s.level = old.level end
        s.races = (old and old.races) or {}
        s.races[race] = true
        entry.services[k] = s
        seen[k] = true
    end
    -- Spells this race was taught before but isn't any more. Spells saved by
    -- older versions have no races; a visit that doesn't list them drops them
    -- (another race's spell comes back when that race visits).
    for k, s in pairs(entry.services) do
        if not seen[k] and (s.races == nil or s.races[race]) then
            if s.races then s.races[race] = nil end
            if s.races == nil or next(s.races) == nil then
                entry.services[k] = nil
                removed = removed + 1
            end
        end
    end
    entry.updated = time()
    return added, removed
end

function Scanner:Scan(tries)
    if not self.IsGeneralTrainer() then return end
    local services = self.ReadServices()
    if #services == 0 then
        if tries < MAX_TRIES then C_Timer.After(SCAN_DELAY, function() Scanner:Scan(tries + 1) end) end
        return
    end
    if not self.IsClassTrainerList(services) then return end -- weapon master or similar

    local class = ns.Class()
    local first = ns.data[class] == nil
    local added, removed = self.Save(class, ns.Race(), services)
    local className = UnitClass("player")
    if first then
        ns.Print(("saved %d %s spells from this trainer. /trainer shows what you can learn at each level.")
            :format(added, className))
    else
        if added > 0 then ns.Print(("added %d new %s spells."):format(added, className)) end
        if removed > 0 then ns.Print(("removed %d %s spells the trainer no longer teaches."):format(removed, className)) end
    end
    if ns.Window then ns.Window:Refresh() end
    if ns.Panel then ns.Panel:Refresh() end
end

ns.On("TRAINER_SHOW", function()
    C_Timer.After(SCAN_DELAY, function() Scanner:Scan(1) end)
end)

-- Older versions could save a weapon master's list as class data: drop any
-- class whose saved spells have no ranks.
function Scanner.DropNonClassData(data)
    for class, entry in pairs(data) do
        if not Scanner.IsClassTrainerList(entry.services or {}) then data[class] = nil end
    end
end

ns.OnLoaded(function() Scanner.DropNonClassData(ns.data) end)
