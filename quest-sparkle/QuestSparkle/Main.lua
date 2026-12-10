-- Decides when to sparkle: the soft-interact object (the one the game picks in
-- front of you) has a nameplate and its tooltip lists an unfinished quest
-- objective. The answer is kept per object, because while the mouse is over
-- something else the tooltip shows that instead.
local _, ns = ...
local Main = {}
ns.Main = Main

local UNIT = "softinteract"
local RECHECK = 0.3 -- seconds: tooltips can update a moment after the event
local TICK = 2      -- seconds between CVar checks (Fishing may put back its own)

local known = {} -- GUID -> true/false, cleared when the quest log changes

local function plain(v) return v ~= nil and not ns.IsSecret(v) end

local function targetPlate()
    local isObject = UnitIsGameObject(UNIT)
    if not plain(isObject) or not isObject then return nil end
    local plate = C_NamePlate.GetNamePlateForUnit(UNIT)
    if not plate or plate:IsForbidden() then return nil end
    return plate
end

function Main.Update()
    if not ns.settings or not ns.settings.enabled then
        ns.Sparkle.Hide()
        return
    end
    local plate = targetPlate()
    local guid = plate and UnitGUID(UNIT)
    if not plain(guid) then
        ns.Sparkle.Hide()
        return
    end
    local data = C_TooltipInfo.GetWorldCursor()
    local quest = ns.Detect.IsQuestObject(data and data.lines, UnitName(UNIT))
    if quest == nil then quest = known[guid] else known[guid] = quest end
    if quest then ns.Sparkle.Show(plate) else ns.Sparkle.Hide() end
end

local function updateSoon()
    Main.Update()
    C_Timer.After(RECHECK, Main.Update)
end

-- Turn on or off: CVars applied or restored, sparkles redrawn.
function Main.Refresh()
    if ns.settings.enabled then ns.CVars.Apply() else ns.CVars.Restore() end
    Main.Update()
end

ns.On("PLAYER_SOFT_INTERACT_CHANGED", updateSoon)
ns.On("NAME_PLATE_UNIT_ADDED", updateSoon)
ns.On("NAME_PLATE_UNIT_REMOVED", Main.Update)
ns.On("QUEST_LOG_UPDATE", function()
    wipe(known)
    updateSoon()
end)

ns.OnLoaded(function()
    Main.Refresh()
    C_Timer.NewTicker(TICK, function()
        if ns.settings.enabled then ns.CVars.Apply() end
        Main.Update()
    end)
end)
