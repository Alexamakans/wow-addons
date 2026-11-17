-- What the planner's panel shows, as plain data (Planner.lua draws it). Pure Lua.
local _, ns = ...
local Model = {}
ns.PlannerModel = Model

local LEG_TIPS = {
    ff = "Timed with the other Frequent Flier status, converted.",
    reverse = "Only timed in the other direction.",
    ["reverse-ff"] = "Only timed in the other direction. Timed with the other Frequent Flier status, converted.",
    span = "Timed as one trip; the stops in between weren't passed close enough to split.",
    untimed = "Not timed yet.",
}
local COST_TIPS = {
    other = "Another character's price; reputation discounts differ.",
    ff = "Seen with the other Frequent Flier status, converted.",
}

-- "Thunder Bluff, Mulgore" -> "Thunder Bluff".
function Model.ShortName(name)
    return ((name:match("^([^,]+),") or name):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function stopRow(a, id, skipped)
    local full = a.nameOf(id)
    return { kind = "stop", name = Model.ShortName(full), full = full, skipped = skipped }
end

-- A leg (or span) between two stops: from and to are its first and last node IDs.
local function legRow(part)
    local row = { kind = "leg", from = part.nodes[1], to = part.nodes[#part.nodes] }
    if not part.seconds then
        row.time, row.tip = "--:--", LEG_TIPS.untimed
        return row
    end
    local tip = part.span and LEG_TIPS.span or nil
    if part.why then tip = (tip and tip .. " " or "") .. LEG_TIPS[part.why] end
    row.time, row.tip = (part.estimated and "~" or "") .. ns.Timings.FormatTime(part.seconds), tip
    return row
end

-- a = { startName, destName, route, parts, nameOf, cost, costWhy, money } (see the plan).
function Model.Build(a)
    local m = {
        title = ("%s to %s"):format(Model.ShortName(a.startName), Model.ShortName(a.destName)),
        rows = {},
    }
    if not (a.route and a.parts) then
        m.state = "unknown"
        return m
    end
    local total, estimated, timed = 0, false, true
    m.rows[1] = stopRow(a, a.route[1])
    for _, part in ipairs(a.parts) do
        m.rows[#m.rows + 1] = legRow(part)
        for i = 2, #part.nodes do
            m.rows[#m.rows + 1] = stopRow(a, part.nodes[i], i < #part.nodes)
        end
        if part.seconds then
            total = total + part.seconds
            estimated = estimated or part.estimated
        else
            timed = false
        end
    end
    m.state = timed and "ok" or "untimed"
    if timed then m.total = (estimated and "~" or "") .. ns.Timings.FormatTime(total) end
    if a.cost then
        m.cost = (a.costWhy and "~" or "") .. a.money(a.cost)
        m.costTip = a.costWhy and COST_TIPS[a.costWhy] or nil
    end
    return m
end
