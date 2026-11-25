-- Learning nodes as you play, on Skyborne characters:
--   hover: the mouse over a node in the world shows a tooltip naming it (readable on
--          Forever, unlike minimap icon tooltips), so a node is within hover range.
--   racial: Read Leyline / Skysight cast at a node gives a 60-minute buff, so a node
--          is within about 30 yd.
local _, ns = ...

local Learn = {}
ns.Learn = Learn

local C = ns.C
local POLL = 0.2
local changed = {}

-- Callbacks run whenever nodes change (the map pins redraw).
function ns.OnNodesChanged(fn)
    changed[#changed + 1] = fn
end

local function notify()
    for _, fn in ipairs(changed) do fn() end
end

-- A node buff from this cast: long (not the 5 s one from casting off a node) and
-- started at the cast, not left over from an earlier one.
function Learn.BuffFresh(aura, castTime)
    return aura.duration >= C.BUFF_MIN_DURATION
        and aura.expirationTime - aura.duration >= castTime - 1
end

function Learn.Faction()
    local f = UnitFactionGroup("player")
    return C.NODE_NAMES[f] and f or nil
end

-- The faction whose nodes to learn and show, or nil (turned off, or not Skyborne).
function Learn.Active()
    if not (ns.settings and ns.settings.enabled and ns.data) then return nil end
    local raceID = select(3, UnitRace("player"))
    if not C.SKYBORNE_RACES[raceID] then return nil end
    return Learn.Faction()
end

function Learn.Range()
    return ns.Store.Range(ns.data, ns.settings.hoverRange)
end

-- instance, x, y in world yards, or nil where the game gives no position.
function Learn.Position()
    local mapID = C_Map.GetBestMapForUnit("player")
    if type(mapID) ~= "number" then return nil end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then return nil end
    local instance, world = C_Map.GetWorldPosFromMapPos(mapID, pos)
    if type(instance) ~= "number" or not world then return nil end
    return instance, world.x, world.y
end

-- Adds an observation; when the learned hover range moved, every pin is redone.
function Learn.Record(faction, kind, instance, x, y)
    local before = Learn.Range()
    local _, added = ns.Store.Add(ns.data, faction,
        { instance = instance, x = x, y = y, kind = kind, t = GetServerTime() }, before)
    local after = Learn.Range()
    if after ~= before then ns.Store.Refresh(ns.data, after) end
    if added then notify() end
end

-- Hover ------------------------------------------------------------------------------

local lastText

-- The mouse is over the 3D world, not a frame. Leaves out tooltips naming a node
-- elsewhere: our own map pins, and the "Elemental Convergence" nearby buff (1271953).
-- Over the world Forever reports no mouse focus at all (seen 2026-11-25), not WorldFrame.
local function overWorld()
    local foci = GetMouseFoci()
    local f = foci and foci[1]
    return f == nil or f == WorldFrame
end

local function poll()
    local faction = Learn.Active()
    if not faction or not GameTooltip:IsShown() or not overWorld()
        or UnitExists("mouseover") then
        lastText = nil
        return
    end
    local text = GameTooltipTextLeft1:GetText()
    if ns.IsSecret(text) then text = nil end
    if text == lastText then return end -- once each time the tooltip starts naming it
    lastText = text
    if text ~= C.NODE_NAMES[faction] then return end
    local instance, x, y = Learn.Position()
    if instance then Learn.Record(faction, "hover", instance, x, y) end
end

-- Racial ----------------------------------------------------------------------------

local pending -- a cast whose buff couldn't be read (auras are secret in combat)

-- true: a node buff from this cast; false: none; nil: auras can't be read now.
local function hasNodeBuff(castTime)
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then
        return nil
    end
    local ok, found = pcall(function()
        for _, id in ipairs(C.NODE_BUFFS) do
            local aura = C_UnitAuras.GetPlayerAuraBySpellID(id)
            if aura and Learn.BuffFresh(aura, castTime) then return true end
        end
        return false
    end)
    if not ok then return nil end
    return found
end

local function check(cast, tries)
    local found = hasNodeBuff(cast.time)
    if found then
        pending = nil
        Learn.Record(cast.faction, "racial", cast.instance, cast.x, cast.y)
    elseif found == nil then
        pending = cast
    elseif tries < 4 then
        C_Timer.After(0.5, function() check(cast, tries + 1) end)
    end
end

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
    if unit ~= "player" or not C.RACIALS[spellID] then return end
    local faction = Learn.Active()
    if not faction then return end
    local instance, x, y = Learn.Position()
    if not instance then return end
    local cast = { faction = faction, instance = instance, x = x, y = y, time = GetTime() }
    C_Timer.After(0.2, function() check(cast, 1) end)
end)

ns.On("PLAYER_REGEN_ENABLED", function()
    local cast = pending
    if not cast then return end
    pending = nil
    -- the buff lasts an hour, so it's still there after the fight
    C_Timer.After(0.5, function() check(cast, 4) end)
end)

ns.On("PLAYER_LOGIN", function()
    C_Timer.NewTicker(POLL, poll)
end)
