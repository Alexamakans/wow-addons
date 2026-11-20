-- Notices listed players on nameplates, as target and under the mouse: styles
-- their plate, plays a warning sound and records and shares a sighting.
local _, ns = ...
local Detect = {}
ns.Detect = Detect

local SIGHT_RECORD_GAP = 10 -- s: don't rewrite our own sighting of a player more often
local lastSound = {} -- lower-cased name -> GetTime() of the last warning

-- name, { level, class, race } for a player unit; nil for non-players and when
-- the name is unknown or secret. Secret fields are nil.
function Detect.UnitInfo(unit)
    local isPlayer = UnitIsPlayer(unit)
    if ns.IsSecret(isPlayer) or not isPlayer then return nil end
    local name = ns.UnitFullName(unit)
    if not name then return nil end
    local level = UnitLevel(unit)
    local _, class = UnitClass(unit)
    local _, race = UnitRace(unit)
    local function clean(v)
        if v == nil or ns.IsSecret(v) then return nil end
        return v
    end
    return name, { level = clean(level), class = clean(class), race = clean(race) }
end

-- True once per player per settings.soundCooldown seconds.
function Detect.SoundDue(key)
    local now = GetTime()
    local last = lastSound[key]
    if last and now - last < ns.settings.soundCooldown then return false end
    lastSound[key] = now
    return true
end

function Detect:Check(unit)
    -- First, so a pooled plate now showing a non-player or a secret name is unstyled.
    ns.KosPlates.UpdateUnit(unit)
    local name, info = Detect.UnitInfo(unit)
    if not name then return end
    if not ns.Store:Match(name) then return end

    local s = ns.settings
    if (s.sound or s.popup) and Detect.SoundDue(ns.Store.Key(name)) then
        if s.sound then PlaySound(SOUNDKIT.RAID_WARNING) end
        -- The big centre-screen text raid warnings use (Blizzard_RaidWarning).
        if s.popup and RaidWarningUtil then
            RaidWarningUtil.AddMessage("KoS: " .. name, ChatTypeInfo and ChatTypeInfo.RAID_WARNING or RED_FONT_COLOR)
        end
    end

    local by = ns.PlayerFullName()
    local sighting = {
        time = GetServerTime(), zone = GetZoneText(), by = by,
        level = info.level, class = info.class, race = info.race,
    }
    local old = ns.Store:Sighting(name)
    if not (old and ns.SameName(old.by, by) and sighting.time - old.time < SIGHT_RECORD_GAP) then
        ns.Store:RecordSighting(name, sighting)
    end
    if ns.Sync then ns.Sync:ShareSighting(name, sighting) end
end

ns.On("NAME_PLATE_UNIT_ADDED", function(unit) Detect:Check(unit) end)
ns.On("PLAYER_TARGET_CHANGED", function() Detect:Check("target") end)
ns.On("UPDATE_MOUSEOVER_UNIT", function() Detect:Check("mouseover") end)

ns.OnLoaded(function()
    ns.Store:OnChange(function(kind)
        if kind == "add" or kind == "del" or kind == "sources" or kind == "overlay" then
            ns.KosPlates.UpdateAll()
        end
    end)
end)
