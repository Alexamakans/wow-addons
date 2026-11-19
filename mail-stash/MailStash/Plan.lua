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

-- Cuts one destination's stacks into mails of PER_MAIL and adds them to plan.batches.
local function cut(plan, dest, all)
    local total = math.ceil(#all / PER_MAIL)
    for i = 1, total do
        local b = { dest = dest, index = i, total = total, stacks = {} }
        for j = (i - 1) * PER_MAIL + 1, math.min(i * PER_MAIL, #all) do b.stacks[#b.stacks + 1] = all[j] end
        plan.batches[#plan.batches + 1] = b
    end
    plan.stackCount = plan.stackCount + #all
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
        cut(plan, d.name, all)
    end
    plan.mailCount = #plan.batches
    return plan
end

-- What the craft queue asked this character to send: exact counts, from whole stacks.
-- sends: CraftPlannerAPI.Sends(me); needed: CraftPlannerAPI.Needed(me), what this
-- character's own queue keeps in its bags: only the bags beyond it can go. Returns
-- { batches, splits = { {bag, slot, count} }, missing = { {itemID, toName, count} } }.
-- While a stack must be split first there are no batches: split, then plan again.
-- mailCount counts the mails once split.
function Plan.BuildRequested(stacks, sends, needed)
    needed = needed or {}
    local plan = { batches = {}, splits = {}, missing = {}, stackCount = 0, mailCount = 0 }
    local free = {} -- itemID → stacks no request has taken yet
    local spare = {} -- itemID → how many may still go: bag total − own need
    for _, s in ipairs(stacks) do
        if not s.refundable then
            free[s.id] = free[s.id] or {}
            table.insert(free[s.id], s)
            spare[s.id] = (spare[s.id] or 0) + (s.count or 1)
        end
    end
    for id, n in pairs(spare) do spare[id] = math.max(0, n - (needed[id] or 0)) end
    local rows = {}
    for _, r in ipairs(sends or {}) do
        if (r.count or 0) > 0 and r.toName then rows[#rows + 1] = r end
    end
    table.sort(rows, function(a, b)
        if a.toName:lower() ~= b.toName:lower() then return a.toName:lower() < b.toName:lower() end
        return a.itemID < b.itemID
    end)

    local dests, byName = {}, {}
    for _, r in ipairs(rows) do
        -- Never more than the spare: whatever stacks go, the own need stays in the bags.
        local want = math.min(r.count, spare[r.itemID] or 0)
        local picked, split = {}, nil
        if want > 0 then picked, split = ns.Split.Pick(free[r.itemID] or {}, want) end
        local used, got = {}, 0
        for _, s in ipairs(picked) do
            used[s] = true
            got = got + (s.count or 1)
        end
        if split then
            used[split.stack] = true
            got = got + split.count
            plan.splits[#plan.splits + 1] = { bag = split.stack.bag, slot = split.stack.slot, count = split.count }
        end
        local left = {}
        for _, s in ipairs(free[r.itemID] or {}) do
            if not used[s] then left[#left + 1] = s end
        end
        if split and split.stack.count - split.count > 0 then
            -- What stays of the split stack is there for later requests. It has no slot
            -- of its own, but no batch is cut while a split is pending, and a split of it
            -- (bag nil) always comes after the real one, which the run does first.
            left[#left + 1] = { id = r.itemID, count = split.stack.count - split.count }
        end
        free[r.itemID] = left
        if spare[r.itemID] then spare[r.itemID] = spare[r.itemID] - got end
        if got < r.count then
            plan.missing[#plan.missing + 1] = { itemID = r.itemID, toName = r.toName, count = r.count - got }
        end
        if #picked > 0 or split then
            local d = byName[r.toName:lower()]
            if not d then
                d = { name = r.toName, stacks = {}, splits = 0 }
                byName[r.toName:lower()] = d
                dests[#dests + 1] = d
            end
            for _, s in ipairs(picked) do d.stacks[#d.stacks + 1] = s end
            if split then d.splits = d.splits + 1 end
        end
    end

    plan.destNames = {}
    for _, d in ipairs(dests) do
        plan.mailCount = plan.mailCount + math.ceil((#d.stacks + d.splits) / PER_MAIL)
        plan.destNames[#plan.destNames + 1] = d.name
    end
    if #plan.splits == 0 then
        for _, d in ipairs(dests) do cut(plan, d.name, d.stacks) end
    end
    return plan
end

-- A send button's label: "Send to Ana Smith (n)", "Send to 2 characters (n)", or with no
-- recipient yet "Send to <fallback> (n)", else "Send (n)".
function Plan.SendLabel(names, n, fallback)
    local whom = #names == 1 and names[1] or (#names > 1 and (#names .. " characters")) or fallback
    if whom and whom ~= "" then return ("Send to %s (%d)"):format(whom, n) end
    return ("Send (%d)"):format(n)
end
