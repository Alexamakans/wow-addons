-- Session stats: casts, catches, fish that got away and what you caught.
local _, ns = ...
local Stats = {}
ns.Stats = Stats

-- A cast with no fishing loot this long after the line comes in got away.
local LOOT_GRACE = 2

local session

function Stats:Reset()
    session = { casts = 0, catches = 0, missed = 0, started = nil, items = {}, order = {}, open = false }
end
Stats:Reset()

function Stats:Get()
    return session
end

function Stats:OnCast()
    -- Recast before the previous cast's grace period ran out, with no loot:
    -- that one got away. (Its timer won't count it once casts has moved on.)
    if session.open then
        session.missed = session.missed + 1
        session.missedCast = session.casts
    end
    session.casts = session.casts + 1
    session.started = session.started or GetTime()
    session.open = true
end

-- The line came in. If no fishing loot follows, the fish got away (or the
-- line was reeled in before a bite).
function Stats:OnCastEnd()
    local s, cast = session, session.casts
    C_Timer.After(LOOT_GRACE, function()
        if s.open and s.casts == cast then
            s.open = false
            s.missed = s.missed + 1
            s.missedCast = cast
        end
    end)
end

-- loot: list of { name, link, quantity }. Counted once per cast.
function Stats:OnCatch(loot)
    if session.open then
        session.open = false
    elseif session.missedCast == session.casts then
        -- Loot arrived after the grace period (lag): it wasn't a miss after all.
        session.missed = session.missed - 1
        session.missedCast = nil
    else
        return
    end
    session.catches = session.catches + 1
    for _, entry in ipairs(loot) do
        local item = session.items[entry.name]
        if not item then
            item = { link = entry.link, count = 0 }
            session.items[entry.name] = item
            session.order[#session.order + 1] = entry.name
        end
        item.count = item.count + entry.quantity
    end
end

function Stats:Lines()
    local s = session
    local minutes = s.started and (GetTime() - s.started) / 60
    local rate = (minutes and minutes >= 1) and (", %.0f catches per hour"):format(s.catches / minutes * 60) or ""
    local lines = { ("%d casts, %d catches, %d got away%s"):format(s.casts, s.catches, s.missed, rate) }
    for _, name in ipairs(s.order) do
        local item = s.items[name]
        lines[#lines + 1] = ("  %dx %s"):format(item.count, item.link or name)
    end
    return lines
end
