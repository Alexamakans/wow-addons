-- Pure rules: one encounter's entries become per-enemy kills, killing blows, assists and
-- deaths ("Derived summary" in the design). Also keeps the tallies cache in
-- ns.db.tallies[group][guid], one set per realm+faction group (Summary.GroupOf).
local _, ns = ...
local Summary = ns.Summary or {}
ns.Summary = Summary

-- 2: tallies split by realm+faction group (ns.db.tallies[group][guid]).
Summary.RULES_VERSION = 2

local OPPOSITE = { Alliance = "Horde", Horde = "Alliance" }

-- The recorder's "<realm id>-<faction>" (ns.Group). Encounters from before it was
-- stored get it from the recorder's GUID and faction, else the enemies' opposite.
-- "?" when neither can be worked out.
function Summary.GroupOf(enc)
    if enc.group then return enc.group end
    local ps = enc.participants or {}
    local me = enc.self and ps[enc.self]
    local faction = me and me.faction
    if not faction then
        for _, p in pairs(ps) do
            if p.side == "enemy" and OPPOSITE[p.faction] then faction = OPPOSITE[p.faction]; break end
        end
    end
    return ns.GroupOf(ns.RealmID(enc.self), faction) or "?"
end

-- The tallies for a group (created on demand).
function Summary.Tallies(group, create)
    local all = ns.db.tallies
    if create and not all[group] then all[group] = {} end
    return all[group]
end
local WINDOW = 120 -- credit window, seconds before a death
local SAME_DEATH = 2 -- death entries for one GUID closer than this are one death

local function usable(guid)
    return type(guid) == "string" and guid ~= "<secret>" and not ns.IsSecret(guid)
end

local function isEnemy(enc, guid)
    local p = usable(guid) and enc.participants and enc.participants[guid]
    return p and p.side == "enemy" or false
end

-- The participant GUID a SENT name belongs to, or nil.
local function byName(enc, name)
    if ns.IsSecret(name) or type(name) ~= "string" or name == "<secret>" then return nil end
    for guid, p in pairs(enc.participants or {}) do
        if ns.SameName(p.name, name) then return guid end
    end
end

function Summary.Qualifies(enc)
    for _, x in ipairs(enc.events or {}) do
        local e = x.e
        if e == "AUTO_HIT" or e == "HONOR" or e == "PVP_KILLS" then return true end
        if e == "SENT" and isEnemy(enc, byName(enc, x.name)) then return true end
        if e == "UNIT_DIED" and isEnemy(enc, x.guid) then return true end
        if e == "PARTY_KILL" and isEnemy(enc, x.target) then return true end
        if e == "TARGETING_YOU" and usable(x.guid) then return true end
        if e == "PLAYER_DEAD" then
            for _, r in ipairs(x.recap or {}) do
                if usable(r.sourceGUID) and r.sourceGUID:find("^Player%-") then return true end
            end
        end
    end
    return false
end

local function anyIn(list, from, to, pred)
    for _, a in ipairs(list) do
        if a.t >= from and a.t <= to and (not pred or pred(a)) then return true end
    end
    return false
end

function Summary.Summarize(enc)
    local out = {}
    local function row(guid)
        local r = out[guid]
        if not r then
            r = { kills = 0, killingBlows = 0, assists = 0, deaths = 0, engaged = false }
            out[guid] = r
        end
        return r
    end

    local engage, help, targeting, dead = {}, {}, {}, {}
    local deaths = {} -- [guid] = { entry, ... } (enemy deaths)
    local function scan(list, current)
        for _, x in ipairs(list or {}) do
            local e = x.e
            if e == "SENT" then
                local g = byName(enc, x.name)
                local p = g and enc.participants[g]
                if p and g ~= enc.self and p.side ~= "self" then
                    if p.side == "enemy" then
                        engage[#engage + 1] = { t = x.t, guid = g }
                        if current then row(g).engaged = true end
                    elseif p.side == "ally" or p.side == "bystander" then
                        help[#help + 1] = { t = x.t, guid = g }
                    end
                end
            elseif e == "AUTO_HIT" and isEnemy(enc, x.guid) then
                engage[#engage + 1] = { t = x.t, guid = x.guid }
                if current then row(x.guid).engaged = true end
            elseif e == "TARGETING_YOU" and isEnemy(enc, x.guid) then
                targeting[#targeting + 1] = { t = x.t, guid = x.guid }
            elseif current and e == "PLAYER_DEAD" then
                dead[#dead + 1] = x
            elseif current and (e == "UNIT_DIED" or e == "PARTY_KILL") then
                local g = e == "UNIT_DIED" and x.guid or x.target
                if isEnemy(enc, g) then
                    deaths[g] = deaths[g] or {}
                    table.insert(deaths[g], x)
                end
            end
        end
    end
    scan(enc.carry, false)
    scan(enc.events, true)

    -- Enemy deaths: kills, killing blows, assists.
    for g, list in pairs(deaths) do
        table.sort(list, function(a, b) return a.t < b.t end)
        local i = 1
        while i <= #list do
            local group, j = { list[i] }, i + 1
            while j <= #list and list[j].t - list[j - 1].t < SAME_DEATH do
                group[#group + 1] = list[j]
                j = j + 1
            end
            i = j
            local at = group[#group].t
            local mine, killer = false, nil
            for _, x in ipairs(group) do
                if x.e == "PARTY_KILL" then
                    if x.attacker == enc.self then mine = true
                    elseif usable(x.attacker) then killer = x.attacker end
                end
            end
            local engaged = anyIn(engage, at - WINDOW, at, function(a) return a.guid == g end)
            local r = row(g)
            if engaged or mine then
                r.kills = r.kills + 1
                r.engaged = true
                if mine then r.killingBlows = r.killingBlows + 1 end
            else
                local helped
                if killer then
                    helped = anyIn(help, at - WINDOW, at, function(a) return a.guid == killer end)
                else
                    helped = anyIn(help, at - WINDOW, at, function(a)
                        local p = enc.participants[a.guid]
                        return (p.side == "ally" or p.side == "bystander") and p.inCombat
                    end)
                end
                if helped then r.assists = r.assists + 1 end
            end
        end
    end

    -- Your deaths: each enemy credited once per death.
    for _, x in ipairs(dead) do
        local credited = {}
        for _, s in ipairs(x.recap or {}) do
            local g = s.sourceGUID
            if usable(g) and g:find("^Player%-") and isEnemy(enc, g) then credited[g] = true end
        end
        for _, a in ipairs(targeting) do
            if a.t >= x.t - WINDOW and a.t <= x.t then credited[a.guid] = true end
        end
        for g in pairs(credited) do
            local r = row(g)
            r.deaths = r.deaths + 1
            r.engaged = true
        end
    end

    -- Enemies with nothing to show (died to others, no assist) stay out.
    for g, r in pairs(out) do
        if not r.engaged and r.assists == 0 then out[g] = nil end
    end
    return out
end

local FIELDS = { "kills", "killingBlows", "assists", "deaths" }

local function apply(enc, summary, sign)
    local tallies = Summary.Tallies(Summary.GroupOf(enc), true)
    for g, r in pairs(summary or {}) do
        local t = tallies[g]
        if not t then
            t = { kills = 0, killingBlows = 0, assists = 0, deaths = 0 }
            tallies[g] = t
        end
        for _, f in ipairs(FIELDS) do t[f] = math.max(0, (t[f] or 0) + sign * (r[f] or 0)) end
    end
end

function Summary.Close(enc)
    local new = Summary.Summarize(enc)
    apply(enc, enc.summary, -1)
    apply(enc, new, 1)
    local tallies = Summary.Tallies(Summary.GroupOf(enc), true)
    enc.summary = new
    local when = enc.ended or enc.start
    for g in pairs(new) do
        local t, p = tallies[g], enc.participants[g] or {}
        t.name = p.name or t.name
        t.class = p.class or t.class
        t.race = p.race or t.race
        if not t.lastFought or (when and when >= t.lastFought) then
            t.lastFought = when
            t.lastZone = enc.zone
        end
    end
end

function Summary.Rebuild()
    ns.db.tallies = {}
    for _, enc in ipairs(ns.db.encounters) do
        enc.summary = nil
        if enc.pvp and not enc.open then Summary.Close(enc) end
    end
    ns.db.rulesVersion = Summary.RULES_VERSION
end
