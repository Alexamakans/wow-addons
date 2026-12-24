-- Which mobs are on you, from nameplates, and what restarts their timers.
local _, ns = ...
local Track = {}
ns.Track = Track

local TICK = 0.2
local list = ns.Leash.New()
local ticker, lastCast

local function readable(v)
    if ns.IsSecret(v) then return nil end
    return v
end

-- Reads every visible nameplate: mobs join, or leave once dead or no longer on you.
local function scan(now)
    local threats = {}
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        local unit = plate.UnitFrame and plate.UnitFrame.unit
        local guid = type(unit) == "string" and readable(UnitGUID(unit))
        if guid and not UnitIsPlayer(unit) then
            local threat = UnitThreatSituation("player", unit)
            if UnitIsDead(unit) then
                list:Leave(guid)
            elseif ns.IsSecret(threat) then
                threats[guid] = false -- can't tell: a listed mob stays, others don't join
            elseif threat then
                list:Join(guid, UnitName(unit), readable(UnitLevel(unit)), now)
                threats[guid] = threat
            else
                list:Leave(guid)
            end
        end
    end
    list:See(threats)
end

function Track.Update()
    local now = GetTime()
    scan(now)
    ns.List.Draw(list:Rows(now, ns.settings.maxRows))
end

local function stop()
    if ticker then ticker:Cancel() end
    ticker = nil
    list:Clear()
    ns.List.Draw({})
end

local function start()
    -- In instances normal mobs don't leash, and the game hides who they are.
    if not ns.settings.enabled or IsInInstance() then return stop() end
    if not ticker then ticker = C_Timer.NewTicker(TICK, Track.Update) end
    Track.Update()
end

-- After a setting or the zone changed.
function Track.Refresh()
    if not ns.settings then return end
    if InCombatLockdown() then start() else stop() end
end

ns.On("PLAYER_REGEN_DISABLED", start)
ns.On("PLAYER_REGEN_ENABLED", stop)
ns.On("PLAYER_ENTERING_WORLD", Track.Refresh)

-- Your own and your pet's casts, to tell spell hits from damage-over-time ticks.
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
    if unit ~= "player" and unit ~= "pet" then return end
    if ns.IsSecret(spellID) or C_Spell.IsSpellHarmful(spellID) then lastCast = GetTime() end
end)

-- The amount (4th) is always secret, and nothing says who did it.
ns.On("UNIT_COMBAT", function(unit, action, _, _, school)
    if not ticker or ns.IsSecret(action) or ns.IsSecret(school) then return end
    local now = GetTime()
    if unit == "player" then
        if ns.Leash.HitsYou(action, school, IsPlayerMoving()) then
            scan(now)
            list:HitYou(now)
        end
    elseif ns.Leash.Restarts(action, school, lastCast and now - lastCast) then
        local guid = readable(UnitGUID(unit))
        if guid then
            scan(now)
            list:Hit(guid, now)
        end
    end
end)

-- Also reaches mobs that die out of nameplate range.
ns.On("UNIT_DIED", function(guid)
    if not ns.IsSecret(guid) and guid then list:Leave(guid) end
end)
