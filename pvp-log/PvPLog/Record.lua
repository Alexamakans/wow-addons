-- Turns game events into entries on the open encounter (Log.lua), and keeps who was
-- there: a 30 s recently-seen cache and the encounter's participants.
local _, ns = ...
local Record = ns.Record or {}
ns.Record = Record

local SEEN_WINDOW = 30 -- s: players seen this long before combat join the encounter
local TARGETING_GAP = 5 -- s: at most one TARGETING_YOU per GUID (or for secrets) this often
local POS_EVERY = 10 -- s between position snapshots
local SECRET = "<secret>"
-- Auto-attack spells: melee, Auto Shot (both from Blizzard_GamepadActionBars), Shoot (wands; unverified).
local AUTO_ATTACK, AUTO_SHOT, SHOOT = 6603, 75, 5019

local seen = {} -- guid -> { p = participant, at = GetTime() }
local plates = {} -- nameplate unit tokens shown now
local lastTargeting, lastSecretTargeting = {}, nil
local lastPos
local lastRaw = { t = nil, keys = {} } -- one raw entry per event, GUID and GetTime()
local ready = false -- the first PLAYER_ENTERING_WORLD has run (Log has resumed)

-- Events are ignored until then: an encounter saved by an earlier session isn't resumed yet.
local function on(event, fn)
    ns.On(event, function(...)
        if ready then return fn(...) end
    end)
end

function Record.Clean(v)
    if ns.IsSecret(v) then return SECRET end
    return v
end

-- nil for nil and secret values (Detect.UnitInfo's rule).
local function value(v)
    if v == nil or ns.IsSecret(v) then return nil end
    return v
end

local function readableGUID(g)
    return not ns.IsSecret(g) and type(g) == "string" and g ~= ""
end

local function isPlayerGUID(g)
    return readableGUID(g) and g:find("^Player%-") ~= nil
end

local function myGUID() return value(UnitGUID("player")) end

-- "self", "enemy", "ally", "bystander", or "unknown" when attackability or factions
-- can't be read (kept out of the friendly sides the summary credits help to).
local function side(unit, guid, faction)
    if guid == myGUID() then return "self" end
    local attack = UnitCanAttack("player", unit)
    local mine = value(UnitFactionGroup("player"))
    if not ns.IsSecret(attack) and attack == true then return "enemy" end
    if faction and mine and faction ~= mine then return "enemy" end
    if ns.IsSecret(attack) or not faction or not mine then return "unknown" end
    local party, raid = UnitInParty(unit), UnitInRaid(unit)
    if (not ns.IsSecret(party) and party) or (not ns.IsSecret(raid) and raid) then return "ally" end
    return "bystander"
end

-- guid, participant for a player unit; nil for non-players and secret GUIDs or names.
-- Copied from KillOnSight's Detect.UnitInfo, plus GUID, sex, guild, faction and side.
function Record.Participant(unit)
    local isPlayer = UnitIsPlayer(unit)
    if ns.IsSecret(isPlayer) or not isPlayer then return nil end
    local guid = UnitGUID(unit)
    if not isPlayerGUID(guid) then return nil end
    local name = ns.UnitFullName(unit)
    if not name then return nil end
    local _, class = UnitClass(unit)
    local _, race = UnitRace(unit)
    local faction = value(UnitFactionGroup(unit))
    local p = {
        name = name, class = value(class), race = value(race), level = value(UnitLevel(unit)),
        sex = value(UnitSex(unit)), guild = value(GetGuildInfo(unit)), faction = faction,
        side = side(unit, guid, faction),
    }
    local combat = UnitAffectingCombat(unit)
    if not ns.IsSecret(combat) then p.inCombat = combat and true or false end
    return guid, p
end

local FIELDS = { "name", "class", "race", "level", "sex", "guild", "faction" }

-- Adds or updates a participant. Side only upgrades (unknown to anything, bystander
-- to ally); inCombat only goes true; other fields: the last readable value wins.
local function update(old, p, server)
    for _, k in ipairs(FIELDS) do
        if p[k] ~= nil then old[k] = p[k] end
    end
    if p.side and p.side ~= "unknown" and (old.side == nil or old.side == "unknown"
        or (old.side == "bystander" and p.side == "ally")) then
        old.side = p.side
    end
    if p.inCombat then old.inCombat = true end
    old.first = old.first or server
    old.last = server
end

local function merge(list, guid, p, server)
    local old = list[guid]
    if not old then
        p.first, p.last = p.first or server, server
        list[guid] = p
        return
    end
    update(old, p, server)
end

local function copy(t)
    local c = {}
    for k, v in pairs(t) do c[k] = v end
    return c
end

-- Participants are flat (no nested tables), so a one-level copy shares nothing.
-- A player unit seen: into the recently-seen cache, and the open encounter.
local function see(unit)
    local guid, p = Record.Participant(unit)
    if not guid then return nil end
    local old = seen[guid]
    if old then update(old.p, p, nil) else seen[guid] = { p = copy(p) } end
    seen[guid].at = GetTime()
    local enc = ns.Log:Open()
    if enc then merge(enc.participants, guid, p, GetServerTime()) end
    return guid, p
end

-- A participant from a GUID alone (kills, deaths, recap), if not there already.
local function joinByGUID(guid, sideIfNew, fallbackName)
    local enc = ns.Log:Open()
    if not enc or not isPlayerGUID(guid) or guid == myGUID() then return end
    local server = GetServerTime()
    if enc.participants[guid] then
        if sideIfNew ~= "unknown" then merge(enc.participants, guid, { side = sideIfNew }, server) end
        return
    end
    local _, class, _, race, sex, name, _, level = GetPlayerInfoByGUID(guid)
    name = value(name)
    if type(name) ~= "string" or name == "" then name = value(fallbackName) end
    if type(name) ~= "string" or name == "" or name == SECRET then name = nil end
    merge(enc.participants, guid, {
        name = name, class = value(class), race = value(race), sex = value(sex), level = value(level),
        side = sideIfNew,
    }, server)
end

local function position(entry)
    local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or type(mapID) ~= "number" or ns.IsSecret(mapID) then return entry end
    local ok2, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    entry.map = mapID
    if ok2 and pos and not ns.IsSecret(pos) then
        local x, y = pos:GetXY()
        entry.x, entry.y = Record.Clean(x), Record.Clean(y)
    end
    return entry
end

local function add(entry)
    ns.Log:Add(GetTime(), entry)
end

local function addPosition()
    lastPos = GetTime()
    add(position({ e = "POS" }))
end

-- Raw unit entries: once per event, GUID (or unit token when it's secret) and GetTime().
local function rawOnce(event, unit)
    if not ns.Log:Open() then return nil end
    local guid = UnitGUID(unit)
    local key = event .. "|" .. (readableGUID(guid) and guid or unit)
    local now = GetTime()
    if lastRaw.t ~= now then lastRaw.t, lastRaw.keys = now, {} end
    if lastRaw.keys[key] then return nil end
    lastRaw.keys[key] = true
    return { guid = readableGUID(guid) and guid or SECRET, unit = unit }
end

-- Recently-seen players (and you) as a fresh participants table for a new encounter.
local function recentParticipants()
    local now, server, out = GetTime(), GetServerTime(), {}
    for guid, s in pairs(seen) do
        if now - s.at <= SEEN_WINDOW then
            local p = copy(s.p)
            p.first, p.last = server, server
            out[guid] = p
        else
            seen[guid] = nil
        end
    end
    local me, p = Record.Participant("player")
    if me then
        p.first, p.last = server, server
        out[me] = p
    end
    return out
end

-- TARGETING_YOU for a hostile player unit targeting you while in combat.
local function checkTargeting(unit)
    if not ns.Log:Open() then return end
    local guid, p = Record.Participant(unit)
    if not guid or p.side ~= "enemy" then return end
    local on = UnitIsUnit(unit .. "target", "player")
    local combat = UnitAffectingCombat(unit)
    local now = GetTime()
    if ns.IsSecret(on) or ns.IsSecret(combat) then
        if not lastSecretTargeting or now - lastSecretTargeting >= TARGETING_GAP then
            lastSecretTargeting = now
            add({ e = "TARGETING_YOU", guid = SECRET, unit = unit })
        end
        return
    end
    if on and combat and (not lastTargeting[guid] or now - lastTargeting[guid] >= TARGETING_GAP) then
        lastTargeting[guid] = now
        add({ e = "TARGETING_YOU", guid = guid, unit = unit })
    end
end

local function scanUnits()
    local units = { "target", "focus", "mouseover" }
    for unit in pairs(plates) do units[#units + 1] = unit end
    for _, unit in ipairs(units) do
        if UnitExists(unit) then
            see(unit)
            checkTargeting(unit)
        end
    end
end

function Record.Tick()
    if not ready then return end
    local now = GetTime()
    ns.Log:Tick(now, GetServerTime())
    for guid, s in pairs(seen) do
        if now - s.at > SEEN_WINDOW then seen[guid] = nil end
    end
    if not ns.Log:Open() then return end
    if not lastPos or now - lastPos >= POS_EVERY then addPosition() end
    scanUnits()
end

local function inInstance()
    local inside = IsInInstance()
    return ns.IsSecret(inside) or inside and true or false
end

-- Seeing players -----------------------------------------------------------------

on("NAME_PLATE_UNIT_ADDED", function(unit)
    plates[unit] = true
    see(unit)
end)
on("NAME_PLATE_UNIT_REMOVED", function(unit) plates[unit] = nil end)
on("PLAYER_TARGET_CHANGED", function() see("target") end)
on("UPDATE_MOUSEOVER_UNIT", function() see("mouseover") end)
on("GROUP_ROSTER_UPDATE", function()
    local raid = IsInRaid()
    for i = 1, GetNumGroupMembers() do
        local unit = raid and ("raid" .. i) or ("party" .. i)
        if UnitExists(unit) then see(unit) end
    end
end)
on("UNIT_TARGET", function(unit) checkTargeting(unit) end)

-- Encounter lifecycle --------------------------------------------------------------

on("PLAYER_REGEN_DISABLED", function()
    if inInstance() then return end
    local wasOpen = ns.Log:Open()
    ns.Log:CombatStarted(GetTime(), GetServerTime(), {
        recorder = ns.PlayerFullName(), self = myGUID(), group = ns.Group(), zone = Record.Clean(GetZoneText()),
        seen = recentParticipants(),
    })
    if not wasOpen then
        lastTargeting, lastSecretTargeting = {}, nil
        addPosition()
    end
end)

on("PLAYER_REGEN_ENABLED", function()
    if not ns.Log:Open() then return end
    addPosition()
    ns.Log:CombatEnded(GetTime())
end)

-- Recording starts here. An open encounter left from an earlier session is closed at
-- its last entry on login (or if stale: Log:Resume). After a /reload it carries on: in
-- combat, until combat ends; out of it, the grace period starts now. Entering an
-- instance closes it.
ns.On("PLAYER_ENTERING_WORLD", function(isInitialLogin)
    ready = true
    local initial = not ns.IsSecret(isInitialLogin) and isInitialLogin == true
    ns.Log:Resume(GetTime(), GetServerTime(), initial, ns.PlayerFullName())
    if inInstance() then
        ns.Log:EnteredInstance(GetServerTime())
    elseif ns.Log:Open() and not UnitAffectingCombat("player") then
        ns.Log:CombatEnded(GetTime())
    end
end)

ns.OnLoaded(function()
    C_Timer.NewTicker(1, Record.Tick)
end)

-- Kills and deaths ---------------------------------------------------------------

local function death(entry)
    entry = position(entry)
    if ns.Log:Open() then
        add(entry)
    else
        ns.Log:Late(GetServerTime(), entry, ns.PlayerFullName())
    end
end

on("UNIT_DIED", function(guid)
    joinByGUID(guid, "unknown")
    death({ e = "UNIT_DIED", guid = Record.Clean(guid) })
end)

on("PARTY_KILL", function(attacker, target)
    -- Only kills by you or your party fire it: the attacker is on your side, the victim isn't.
    joinByGUID(attacker, "ally")
    joinByGUID(target, "enemy")
    death({ e = "PARTY_KILL", attacker = Record.Clean(attacker), target = Record.Clean(target) })
end)

on("PLAYER_DEAD", function()
    local entry = position({ e = "PLAYER_DEAD", recap = {} })
    local events = C_DeathRecap.GetRecapEvents()
    if ns.IsSecret(events) or type(events) ~= "table" then
        entry.recapSecret = true
    else
        for i, ev in ipairs(events) do
            local c = {}
            if ns.IsSecret(ev) or type(ev) ~= "table" then
                c.secret = true
            else
                for k, v in pairs(ev) do c[k] = Record.Clean(v) end
            end
            entry.recap[i] = c
            joinByGUID(c.sourceGUID, "enemy", c.sourceName)
        end
    end
    add(entry)
    ns.Log:Died(GetServerTime())
end)

on("CHAT_MSG_COMBAT_HONOR_GAIN", function(text) add({ e = "HONOR", text = Record.Clean(text) }) end)
on("PLAYER_PVP_KILLS_CHANGED", function()
    local hk = GetPVPSessionStats()
    add({ e = "PVP_KILLS", hk = Record.Clean(hk) })
end)

-- Your casts and auto-attacks ------------------------------------------------------

on("UNIT_SPELLCAST_SENT", function(unit, target, castGUID, spellID)
    if unit ~= "player" then return end
    add({ e = "SENT", name = Record.Clean(target), cast = Record.Clean(castGUID), spell = Record.Clean(spellID) })
end)

for _, event in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP" }) do
    local name = event:gsub("^UNIT_", "")
    on(event, function(unit, castGUID, spellID)
        if unit ~= "player" then return end
        add({ e = name, cast = Record.Clean(castGUID), spell = Record.Clean(spellID) })
    end)
end

-- A secret answer counts as false.
local function yes(v) return not ns.IsSecret(v) and v == true end

local function autoAttacking()
    return yes(C_Spell.IsCurrentSpell(AUTO_ATTACK)) or yes(C_Spell.IsAutoRepeatSpell(AUTO_SHOT))
        or yes(C_Spell.IsAutoRepeatSpell(SHOOT))
end

-- Raw unit events ------------------------------------------------------------------

on("UNIT_COMBAT", function(unit, action, flagText, _, school)
    if not ns.Log:Open() then return end
    if unit == "target" and action ~= "HEAL" and action ~= "ENERGIZE" and autoAttacking() then
        local guid, p = Record.Participant("target")
        if guid and p.side == "enemy" then add({ e = "AUTO_HIT", guid = guid }) end
    end
    local entry = rawOnce("UNIT_COMBAT", unit)
    if not entry then return end
    entry.e = "UNIT_COMBAT"
    entry.action, entry.flag, entry.school = Record.Clean(action), Record.Clean(flagText), Record.Clean(school)
    add(entry)
end)

on("UNIT_AURA", function(unit, info)
    local entry = rawOnce("UNIT_AURA", unit)
    if not entry then return end
    entry.e = "AURA"
    if not C_Secrets.ShouldAurasBeSecret() and type(info) == "table" and not ns.IsSecret(info) then
        entry.full = Record.Clean(info.isFullUpdate)
        if type(info.addedAuras) == "table" and not ns.IsSecret(info.addedAuras) then
            entry.added = {}
            for i, a in ipairs(info.addedAuras) do
                local src = a.sourceUnit
                local srcGUID = (not ns.IsSecret(src) and type(src) == "string") and UnitGUID(src) or nil
                entry.added[i] = { spell = Record.Clean(a.spellId), name = Record.Clean(a.name),
                    source = Record.Clean(srcGUID) }
            end
        end
        if type(info.removedAuraInstanceIDs) == "table" and not ns.IsSecret(info.removedAuraInstanceIDs) then
            entry.removed = {}
            for i, id in ipairs(info.removedAuraInstanceIDs) do entry.removed[i] = Record.Clean(id) end
        end
    end
    add(entry)
end)

on("UNIT_FLAGS", function(unit)
    local entry = rawOnce("UNIT_FLAGS", unit)
    if not entry then return end
    see(unit)
    entry.e = "UNIT_FLAGS"
    entry.combat = Record.Clean(UnitAffectingCombat(unit))
    entry.pvp = Record.Clean(UnitIsPVP(unit))
    add(entry)
end)

for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS" }) do
    on(event, function()
        if not ns.Log:Open() then return end
        add(position({ e = "ZONE", event = event, zone = Record.Clean(GetZoneText()),
            subzone = Record.Clean(GetSubZoneText()) }))
    end)
end
