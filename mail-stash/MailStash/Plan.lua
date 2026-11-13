-- The send plan: which bag stacks go to whom, cut into mails. Pure.
-- stacks: { bag, slot, id, count, classID, subClassID, name, icon } (mailable only).
local _, ns = ...

local Plan = {}
ns.Plan = Plan

local PER_MAIL = ATTACHMENTS_MAX_SEND or 12

-- Why the default destination can't be used: nil, "no destination" or "self".
function Plan.Blocked(settings, isSelf)
    local d = settings.destination
    if type(d) ~= "string" or d == "" then return "no destination" end
    if isSelf(d) then return "self" end
end

local function byName(a, b)
    if a.name ~= b.name then return (a.name or "") < (b.name or "") end
    return a.id < b.id
end

-- Adds a stack to the line for its item in list (keyed through index).
local function addTo(list, index, s, extra)
    local line = index[s.id]
    if not line then
        line = { id = s.id, name = s.name, icon = s.icon, count = 0, stacks = {} }
        for k, v in pairs(extra or {}) do line[k] = v end
        index[s.id] = line
        list[#list + 1] = line
    end
    line.count = line.count + (s.count or 1)
    line.stacks[#line.stacks + 1] = s
end

-- The stacks to hold back for each reserved item: largest first, until the kept
-- total reaches the reserved count. Returns { [stack] = reason }.
local function reserve(stacks, reserved, unmailable)
    local held, byItem = {}, {}
    for _, s in ipairs(stacks) do
        if reserved[s.id] and not unmailable[s.id] and not s.refundable then
            byItem[s.id] = byItem[s.id] or {}
            table.insert(byItem[s.id], s)
        end
    end
    for id, list in pairs(byItem) do
        table.sort(list, function(a, b) return (a.count or 1) > (b.count or 1) end)
        local total = 0
        for _, s in ipairs(list) do
            if total >= reserved[id].count then break end
            held[s] = reserved[id].reason
            total = total + (s.count or 1)
        end
    end
    return held
end

-- reserved: { [itemID] = {count, reason} }, kept back ahead of the rules.
function Plan.Build(stacks, lists, settings, isSelf, skipped, unmailable, reserved)
    skipped, unmailable = skipped or {}, unmailable or {}
    local held = reserve(stacks, reserved or {}, unmailable)
    local blocked = Plan.Blocked(settings, isSelf)
    local plan = { dests = {}, kept = {}, skippedLines = {}, batches = {}, stackCount = 0, mailCount = 0 }
    local destByName, keptIndex, skippedIndex = {}, {}, {}

    for _, s in ipairs(stacks) do
        if unmailable[s.id] then
            addTo(plan.kept, keptIndex, s, { reason = "can't be mailed" })
        elseif s.refundable then
            -- Attaching it would ask to give up the refund, and lock the mail meanwhile.
            addTo(plan.kept, keptIndex, s, { reason = "refundable" })
        elseif held[s] then
            addTo(plan.kept, keptIndex, s, { reason = held[s] })
        else
            local action, detail = ns.Rules.Decide(s, lists, settings, isSelf)
            if action == "send" and (detail == nil or detail == "" or isSelf(detail)) then
                action, detail = "keep", "no destination"
            end
            if action == "keep" then
                addTo(plan.kept, keptIndex, s, { reason = detail })
            elseif skipped[s.id] then
                addTo(plan.skippedLines, skippedIndex, s, { dest = detail })
            else
                -- One destination however its name is capitalised.
                local d = destByName[detail:lower()]
                if not d then
                    d = { name = detail, lines = {}, index = {} }
                    destByName[detail:lower()] = d
                    plan.dests[#plan.dests + 1] = d
                end
                addTo(d.lines, d.index, s)
            end
        end
    end

    -- The default destination first, the rest by name.
    local default = not blocked and settings.destination
    table.sort(plan.dests, function(a, b)
        local ad, bd = ns.SameName(a.name, default), ns.SameName(b.name, default)
        if ad ~= bd then return ad end
        return a.name < b.name
    end)
    table.sort(plan.kept, byName)
    table.sort(plan.skippedLines, byName)

    for _, d in ipairs(plan.dests) do
        d.index = nil
        table.sort(d.lines, byName)
        local all = {}
        for _, line in ipairs(d.lines) do
            for _, s in ipairs(line.stacks) do all[#all + 1] = s end
        end
        local total = math.ceil(#all / PER_MAIL)
        for i = 1, total do
            local b = { dest = d.name, index = i, total = total, stacks = {} }
            for j = (i - 1) * PER_MAIL + 1, math.min(i * PER_MAIL, #all) do b.stacks[#b.stacks + 1] = all[j] end
            plan.batches[#plan.batches + 1] = b
        end
        plan.stackCount = plan.stackCount + #all
    end
    plan.mailCount = #plan.batches
    return plan
end
