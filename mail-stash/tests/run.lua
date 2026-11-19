-- Offline tests for MailStash. Run: luajit tests/run.lua (from mail-stash/)
-- Rules and Plan are pure; Run is driven through a fake game api.
local failures, passed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

-- Loads the named modules (files under MailStash/) into a fresh ns.
local function load(...)
    local ns = {}
    CreateFrame = CreateFrame or function() return { RegisterEvent = function() end, SetScript = function() end } end
    assert(loadfile("MailStash/Common.lua"))("MailStash", ns)
    for _, file in ipairs({ ... }) do
        assert(loadfile("MailStash/" .. file .. ".lua"))("MailStash", ns)
    end
    return ns
end

local function settings(over)
    local s = { destination = "Bank Alt", keepPotions = true, keepElixirs = true, keepFlasks = true, keepFood = true,
        keepBandages = true, keepReagents = true, keepAmmo = true, keepTools = true, keepCamping = true, keepGear = true, keepJunk = true }
    for k, v in pairs(over or {}) do s[k] = v end
    return s
end
local function lists(over)
    local l = { keep = {}, send = {}, routes = {} }
    for k, v in pairs(over or {}) do l[k] = v end
    return l
end
local function isSelf(n) return n == "Me Self" end
local HERB = { id = 765, classID = 7, subClassID = 9 }
local POTION = { id = 118, classID = 0, subClassID = 1 }
local PICK = { id = 2901, classID = 2, subClassID = 14 }

-- Rules ------------------------------------------------------------------------

test("rules: plain item goes to the default destination", function()
    local R = load("Rules").Rules
    local a, d = R.Decide(HERB, lists(), settings(), isSelf)
    eq(a, "send"); eq(d, "Bank Alt")
end)

test("rules: default categories keep", function()
    local R = load("Rules").Rules
    local function check(item, reason)
        local a, d = R.Decide(item, lists(), settings(), isSelf)
        eq(a, "keep", reason); eq(d, reason)
    end
    check(POTION, "potion")
    check(PICK, "tool")
    check({ id = 1, classID = 6, subClassID = 2 }, "ammo")
    check({ id = 2, classID = 5, subClassID = 0 }, "reagent")
    check({ id = 17020, classID = 15, subClassID = 1 }, "reagent") -- Arcane Powder on Forever
    check({ id = 6256, classID = 2, subClassID = 20 }, "tool")
    local a, d = R.Decide(POTION, lists(), settings({ keepPotions = false }), isSelf)
    eq(a, "send"); eq(d, "Bank Alt")
end)

test("rules: keep list beats everything", function()
    local R = load("Rules").Rules
    local a, d = R.Decide(HERB, lists({ keep = { [765] = true }, routes = { { item = 765, to = "X" } } }), settings(), isSelf)
    eq(a, "keep"); eq(d, "keep list")
end)

test("rules: always-send beats a default category", function()
    local R = load("Rules").Rules
    local a, d = R.Decide(POTION, lists({ send = { [118] = true } }), settings(), isSelf)
    eq(a, "send"); eq(d, "Bank Alt")
end)

test("rules: a route beats a default category", function()
    local R = load("Rules").Rules
    local a, d = R.Decide(POTION, lists({ routes = { { class = 0, subclass = 1, to = "Pot Alt" } } }), settings(), isSelf)
    eq(a, "send"); eq(d, "Pot Alt")
end)

test("rules: item route beats category route", function()
    local R = load("Rules").Rules
    local a, d = R.Decide(HERB, lists({ routes = { { class = 7, to = "A" }, { item = 765, to = "B" } } }), settings(), isSelf)
    eq(a, "send"); eq(d, "B")
    a, d = R.Decide(HERB, lists({ routes = { { class = 7, subclass = 9, to = "C" }, { class = 7, to = "A" } } }), settings(), isSelf)
    eq(a, "send"); eq(d, "C")
    a, d = R.Decide(HERB, lists({ routes = { { class = 7, subclass = 5, to = "C" }, { class = 7, to = "A" } } }), settings(), isSelf)
    eq(a, "send"); eq(d, "A")
end)

test("rules: route to self keeps, even always-send", function()
    local R = load("Rules").Rules
    local a, d = R.Decide(HERB, lists({ send = { [765] = true }, routes = { { item = 765, to = "Me Self" } } }), settings(), isSelf)
    eq(a, "keep"); eq(d, "route to self")
end)

-- Plan -------------------------------------------------------------------------

local slot = 0
local function stack(id, count, classID, subClassID)
    slot = slot + 1
    return { bag = 0, slot = slot, id = id, count = count, classID = classID or 7, subClassID = subClassID or 9,
        name = "Item " .. id, icon = 1 }
end

test("plan: 30 stacks across two destinations → 12/12/6 for A, then B", function()
    local P = load("Rules", "Plan").Plan
    local stacks = {}
    for i = 1, 26 do stacks[#stacks + 1] = stack(765, 20) end
    for i = 1, 4 do stacks[#stacks + 1] = stack(2589, 20, 7, 5) end
    local plan = P.Build(stacks, lists({ routes = { { class = 7, subclass = 5, to = "Cloth Alt" } } }), settings(), isSelf)
    eq(#plan.batches, 4); eq(plan.mailCount, 4); eq(plan.stackCount, 30)
    local want = { { "Bank Alt", 1, 3, 12 }, { "Bank Alt", 2, 3, 12 }, { "Bank Alt", 3, 3, 2 }, { "Cloth Alt", 1, 1, 4 } }
    for i, w in ipairs(want) do
        local b = plan.batches[i]
        eq(b.dest, w[1]); eq(b.index, w[2]); eq(b.total, w[3]); eq(#b.stacks, w[4], "batch " .. i)
    end
    eq(plan.dests[1].name, "Bank Alt"); eq(plan.dests[2].name, "Cloth Alt")
end)

test("plan: lines sum stacks per item; kept items listed with reason", function()
    local P = load("Rules", "Plan").Plan
    local plan = P.Build({ stack(765, 20), stack(765, 14), stack(118, 5, 0, 1) }, lists(), settings(), isSelf)
    eq(#plan.dests[1].lines, 1); eq(plan.dests[1].lines[1].count, 34); eq(#plan.dests[1].lines[1].stacks, 2)
    eq(#plan.kept, 1); eq(plan.kept[1].id, 118); eq(plan.kept[1].reason, "potion"); eq(plan.kept[1].count, 5)
end)

test("plan: skipped items stay out after a rebuild", function()
    local P = load("Rules", "Plan").Plan
    local stacks = { stack(765, 20), stack(2589, 20, 7, 5) }
    for _ = 1, 2 do
        local plan = P.Build(stacks, lists(), settings(), isSelf, { [765] = true })
        eq(plan.stackCount, 1); eq(plan.batches[1].stacks[1].id, 2589)
        eq(#plan.skippedLines, 1); eq(plan.skippedLines[1].id, 765); eq(plan.skippedLines[1].dest, "Bank Alt")
    end
end)

test("plan: unmailable items are kept, with the reason", function()
    local P = load("Rules", "Plan").Plan
    local plan = P.Build({ stack(765, 20) }, lists(), settings(), isSelf, nil, { [765] = true })
    eq(plan.stackCount, 0); eq(#plan.dests, 0); eq(#plan.skippedLines, 0)
    eq(#plan.kept, 1); eq(plan.kept[1].reason, "can't be mailed")
end)

test("plan: no destination / self destination sends nothing", function()
    local P = load("Rules", "Plan").Plan
    local stacks = { stack(765, 20), stack(2589, 20, 7, 5) }
    local l = lists({ routes = { { class = 7, subclass = 5, to = "Cloth Alt" } } })
    local plan = P.Build(stacks, l, settings({ destination = "" }), isSelf)
    eq(P.Blocked(settings({ destination = "" }), isSelf), "no destination")
    eq(plan.stackCount, 1); eq(plan.batches[1].dest, "Cloth Alt")
    plan = P.Build(stacks, l, settings({ destination = "Me Self" }), isSelf)
    eq(P.Blocked(settings({ destination = "Me Self" }), isSelf), "self")
    eq(plan.stackCount, 1)
    eq(P.Blocked(settings(), isSelf), nil)
end)

test("plan: reserved keeps enough stacks", function()
    local P = load("Rules", "Plan").Plan
    local plan = P.Build({ stack(765, 5), stack(765, 20), stack(765, 10) }, lists(), settings(), isSelf, nil, nil,
        { [765] = { count = 12, reason = "queued for crafting" } })
    eq(#plan.kept, 1); eq(plan.kept[1].reason, "queued for crafting"); eq(plan.kept[1].count, 20)
    eq(plan.stackCount, 2); eq(plan.dests[1].lines[1].count, 15)
end)

test("plan: reserved beats always-send", function()
    local P = load("Rules", "Plan").Plan
    local plan = P.Build({ stack(765, 20), stack(765, 20) }, lists({ send = { [765] = true } }), settings(), isSelf, nil, nil,
        { [765] = { count = 1, reason = "queued for crafting" } })
    eq(#plan.kept, 1); eq(#plan.kept[1].stacks, 1); eq(plan.stackCount, 1)
end)

-- Run --------------------------------------------------------------------------

-- A fake game: bags, the Send Mail boxes and attachments, and a timer queue.
local function fakeRun(bagStacks, refuse)
    UnitName = function() return "Me", "Self" end
    local ns = load("Core", "Rules", "Split", "Plan", "Run")
    ns.settings = settings()
    ns.data = { keep = {}, send = {}, routes = {}, chars = {} }
    local g = { bags = bagStacks, attached = {}, pending = {}, attachCalls = {}, name = "", subject = "", timers = {}, refuse = refuse or {} }
    ns.Run.api = {
        ReadBags = function()
            local out = {}
            for _, s in ipairs(g.bags) do out[#out + 1] = s end
            return out
        end,
        Attach = function(bag, slot, index)
            g.indexes = g.indexes or {}
            g.indexes[#g.indexes + 1] = index
            for _, s in ipairs(g.bags) do
                if s.bag == bag and s.slot == slot then
                    g.attachCalls[#g.attachCalls + 1] = s.id
                    if g.swap then
                        -- The item was used (say, equipped): the old piece takes its slot.
                        for i, b in ipairs(g.bags) do
                            if b == s then
                                g.bags[i] = { bag = s.bag, slot = s.slot, id = s.id + 1000, count = 1,
                                    classID = 4, subClassID = 1, name = "Old piece" }
                            end
                        end
                    elseif g.slow or (g.slowSlots and g.slowSlots[s.slot]) then
                        g.pending[#g.pending + 1] = s
                    elseif not g.refuse[s.id] then
                        g.attached[#g.attached + 1] = s
                    end
                end
            end
            ns.Run:OnAttachClick() -- the game's attach path runs the same hook a user click does
        end,
        ClearAttachments = function()
            if not g.stuckAttach then g.attached = {} end
            ns.Run:OnAttachClick()
        end,
        AttachedCount = function() return #g.attached end,
        -- A planned stack that isn't attached: still in its slot and unlocked (refused),
        -- locked (on its way in), or gone.
        SlotState = function(bag, slot, id)
            for _, s in ipairs(g.pending) do
                if s.bag == bag and s.slot == slot then return "pending" end
            end
            -- Attached stacks that stay in the bag are locked there.
            for _, s in ipairs(g.attached) do
                if s.bag == bag and s.slot == slot then return "pending" end
            end
            for _, s in ipairs(g.bags) do
                if s.bag == bag and s.slot == slot and s.id == id then return "refused" end
            end
            return "gone"
        end,
        AttachedCounts = function()
            local ids = {}
            for _, s in ipairs(g.attached) do ids[s.id] = (ids[s.id] or 0) + 1 end
            return ids
        end,
        SetName = function(t) g.name = t; ns.Run:OnNameChanged(false) end,
        SetSubject = function(t) g.subject = t end,
        GetSubject = function() return g.subject end,
        After = function(_, fn) g.timers[#g.timers + 1] = fn end,
        InCombat = function() return g.combat end,
        CanAttach = function() return not g.hidden end,
        Send = function() g.autoSent = true end,
        Targeting = function() return g.targeting end,
        IsReply = function() return g.reply end,
        ResetMoney = function() g.moneyReset = true end,
        AnyLocked = function() return g.locked end,
        Split = function(bag, slot, count) g.splits = g.splits or {}; table.insert(g.splits, { bag, slot, count }) end,
        PickupTo = function() return g.freeSlot or false end,
    }
    -- Simulates a sent mail: attached stacks leave the bags.
    function g.send()
        ns.Run:OnSendMail()
        local gone = {}
        for _, s in ipairs(g.attached) do gone[s] = true end
        local left = {}
        for _, s in ipairs(g.bags) do if not gone[s] then left[#left + 1] = s end end
        g.bags, g.attached = left, {}
        ns.Run.events.MAIL_SEND_SUCCESS()
    end
    function g.deliver()
        for _, st in ipairs(g.pending) do g.attached[#g.attached + 1] = st end
        g.pending = {}
    end
    function g.flush()
        local t = g.timers
        g.timers = {}
        for _, fn in ipairs(t) do fn() end
    end
    return ns, g
end

local function herbs(n)
    local t = {}
    for i = 1, n do t[i] = { bag = 0, slot = i, id = 765, count = 20, classID = 7, subClassID = 9, name = "Peacebloom" } end
    return t
end

test("run: start loads batch 1 with name and subject", function()
    local ns, g = fakeRun(herbs(14))
    ns.Run:Start()
    eq(#g.attachCalls, 12); eq(g.name, "Bank Alt"); eq(g.subject, "Stash 1/2"); eq(ns.Run.state, "loaded")
    eq(ns.Run.active, true)
end)

test("run: next batch waits for bags to settle", function()
    local ns, g = fakeRun(herbs(14))
    ns.Run:Start()
    g.send()
    eq(ns.Run.state, "waiting"); eq(#g.attachCalls, 12)
    ns.Run.events.BAG_UPDATE_DELAYED()
    eq(#g.attachCalls, 14); eq(g.subject, "Stash 2/2"); eq(ns.Run.state, "loaded")
    -- The fallback timer must not load it twice.
    g.flush()
    eq(#g.attachCalls, 14)
    g.send(); ns.Run.events.BAG_UPDATE_DELAYED()
    eq(ns.Run.state, "done"); eq(ns.Run.active, false)
end)

test("run: fallback timer loads the next batch without a bag update", function()
    local ns, g = fakeRun(herbs(14))
    ns.Run:Start()
    g.send()
    g.flush()
    eq(#g.attachCalls, 14); eq(ns.Run.state, "loaded")
end)

test("run: own edits don't cancel, user edits do", function()
    local ns, g = fakeRun(herbs(3))
    ns.Run:Start()
    eq(ns.Run.active, true)
    ns.Run:OnNameChanged(false)
    eq(ns.Run.active, true, "programmatic text change")
    ns.Run:OnNameChanged(true)
    eq(ns.Run.active, false, "user typed")
    ns.Run:Start()
    ns.Run:OnAttachClick()
    eq(ns.Run.active, false, "user clicked an attachment")
end)

test("run: an item that won't attach is dropped, not retried", function()
    local bags = herbs(2)
    bags[#bags + 1] = { bag = 1, slot = 1, id = 2589, count = 20, classID = 7, subClassID = 5, name = "Linen" }
    local ns, g = fakeRun(bags, { [765] = true })
    ns.Run:Start()
    g.flush() -- the attach check
    eq(ns.Run.unmailable[765], true); eq(ns.Run.unmailable[2589], nil)
    local calls = #g.attachCalls
    g.send(); ns.Run.events.BAG_UPDATE_DELAYED()
    eq(#g.attachCalls, calls, "765 not attached again")
    eq(ns.Run.state, "done")
end)

test("run: auto-send sends the next mail once attachments are checked", function()
    local ns, g = fakeRun(herbs(14))
    ns.settings.autoSend = true
    ns.Run:Start()
    g.flush()
    eq(g.autoSent, nil, "the first mail always waits for a click")
    g.send(); ns.Run.events.BAG_UPDATE_DELAYED()
    g.flush()
    eq(g.autoSent, true)
end)

test("run: MAIL_CLOSED forgets unticks", function()
    local ns, g = fakeRun(herbs(2))
    ns.Run:Toggle(765, false)
    eq(ns.Run:Plan().stackCount, 0)
    ns.Run.events.MAIL_CLOSED()
    eq(ns.Run:Plan().stackCount, 2)
end)

test("run: nothing is attached once the Send Mail tab is gone", function()
    local ns, g = fakeRun(herbs(14))
    ns.Run:Start()
    g.send()
    g.hidden = true -- a Reply switches back to the Inbox after sending
    ns.Run.events.BAG_UPDATE_DELAYED()
    g.flush()
    eq(#g.attachCalls, 12); eq(ns.Run.active, false)
end)

test("run: quick unticks reload once and ban nothing", function()
    local bags = herbs(14)
    bags[#bags + 1] = { bag = 1, slot = 1, id = 2589, count = 20, classID = 7, subClassID = 5, name = "Linen" }
    bags[#bags + 1] = { bag = 1, slot = 2, id = 4306, count = 20, classID = 7, subClassID = 5, name = "Silk" }
    local ns, g = fakeRun(bags)
    ns.Run:Start()
    g.flush()
    local before = #g.attachCalls
    ns.Run:Toggle(2589, false)
    ns.Run:Toggle(4306, false)
    g.flush(); g.flush()
    eq(#g.attachCalls - before, 12, "one reload"); eq(next(ns.Run.unmailable), nil)
end)

test("run: a finished run still re-plans the bags", function()
    local ns, g = fakeRun(herbs(2))
    ns.Run:Start()
    g.send(); ns.Run.events.BAG_UPDATE_DELAYED()
    eq(ns.Run.state, "done")
    g.bags = herbs(3)
    eq(ns.Run:CurrentPlan().stackCount, 3)
end)

test("run: auto-send carries on after a mid-run untick", function()
    local bags = herbs(30)
    bags[#bags + 1] = { bag = 1, slot = 1, id = 2589, count = 20, classID = 7, subClassID = 5, name = "Linen" }
    local ns, g = fakeRun(bags)
    ns.settings.autoSend = true
    ns.Run:Start()
    g.send(); ns.Run.events.BAG_UPDATE_DELAYED()
    ns.Run:Toggle(2589, false) -- reloads the second mail
    g.flush(); g.flush()
    eq(g.autoSent, true)
end)

test("run: a cancel re-plans before anyone is told", function()
    local ns, g = fakeRun(herbs(2))
    ns.Run:Start()
    g.bags = herbs(5)
    local seen
    ns.Run.OnChange(function(run) seen = run.plan.stackCount end)
    ns.Run:Cancel()
    eq(seen, 5)
end)

test("run: stash in combat waits for combat to end", function()
    local ns, g = fakeRun(herbs(3))
    g.combat = true
    ns.Run:Start()
    eq(#g.attachCalls, 0); eq(ns.Run.paused, "combat"); eq(ns.Run.active, true)
    g.combat = false
    ns.Run.events.PLAYER_REGEN_ENABLED()
    eq(#g.attachCalls, 3); eq(ns.Run.state, "loaded")
end)

test("run: slow attachments are waited for, not banned", function()
    local ns, g = fakeRun(herbs(14))
    g.slow = true
    ns.Run:Start()
    g.flush() -- first check: everything still on its way in
    eq(next(ns.Run.unmailable), nil); eq(ns.Run.state, "loaded"); eq(#g.attachCalls, 12)
    for _, st in ipairs(g.pending) do g.attached[#g.attached + 1] = st end
    g.pending = {}
    g.flush() -- the re-check
    eq(next(ns.Run.unmailable), nil); eq(#g.attachCalls, 12, "nothing re-attached")
end)

test("run: an attachment that never arrives is given up on after a few checks", function()
    local ns, g = fakeRun(herbs(2))
    g.slow = true
    ns.Run:Start()
    for _ = 1, 20 do g.flush() end
    eq(#g.timers, 0, "no endless re-checks")
end)

test("run: MAIL_FAILED only fails a mail that is being sent", function()
    local ns, g = fakeRun(herbs(3))
    ns.Run:Start()
    ns.Run.events.MAIL_FAILED() -- e.g. a refused attachment, before any Send
    eq(ns.Run.state, "loaded"); eq(ns.Run.active, true)
    ns.Run:OnSendMail()
    ns.Run.events.MAIL_FAILED()
    eq(ns.Run.state, "failed"); eq(ns.Run.active, false)
end)

test("run: items that vanish instead of attaching stop the run, never reload", function()
    local ns, g = fakeRun(herbs(3))
    g.swap = true
    ns.Run:Start()
    for _ = 1, 10 do g.flush() end
    eq(#g.attachCalls, 3, "the swapped-in pieces are never touched")
    eq(ns.Run.state, "stuck"); eq(ns.Run.active, false)
end)

test("run: a send with no answer fails after a timeout; a late success still carries on", function()
    local ns, g = fakeRun(herbs(14))
    ns.Run:Start()
    g.flush()
    ns.Run:OnSendMail()
    g.flush() -- the send timeout
    eq(ns.Run.state, "failed")
    -- The answer arrives after all: the mail went, so the run goes on.
    g.bags, g.attached = herbs(2), {}
    ns.Run.events.MAIL_SEND_SUCCESS()
    eq(ns.Run.state, "waiting")
    ns.Run.events.BAG_UPDATE_DELAYED()
    eq(ns.Run.state, "loaded"); eq(g.subject, "Stash 2/2")
end)

test("run: an older send's fallback timer doesn't load early", function()
    local ns, g = fakeRun(herbs(30))
    ns.Run:Start()
    g.send()
    local old = g.timers
    g.timers = {}
    ns.Run.events.BAG_UPDATE_DELAYED() -- mail 2 loads
    g.send()                          -- mail 2 sent: waiting for its bags
    local calls = #g.attachCalls
    for _, fn in ipairs(old) do fn() end -- mail 1's timers fire late
    eq(ns.Run.state, "waiting"); eq(#g.attachCalls, calls)
end)

test("run: auto-send waits for every stack, not just one per item", function()
    local ns, g = fakeRun(herbs(14))
    ns.settings.autoSend = true
    ns.Run:Start()
    g.flush()
    g.send()
    g.slowSlots = { [14] = true } -- the second mail's last stack is slow
    ns.Run.events.BAG_UPDATE_DELAYED()
    g.flush()
    eq(g.autoSent, nil, "slot 14 is still on its way")
    g.deliver()
    g.flush()
    eq(g.autoSent, true)
end)

test("run: after a timeout, a mail sent by hand doesn't restart the run", function()
    local ns, g = fakeRun(herbs(14))
    ns.settings.autoSend = true
    ns.Run:Start()
    g.flush()
    ns.Run:OnSendMail()
    g.flush() -- the send times out
    eq(ns.Run.state, "failed")
    -- The player takes over: types a name and sends their own mail.
    ns.Run:OnNameChanged(true)
    g.attached = {}
    ns.Run:OnSendMail()
    ns.Run.events.MAIL_SEND_SUCCESS()
    ns.Run.events.BAG_UPDATE_DELAYED()
    g.flush()
    eq(ns.Run.state, "failed"); eq(ns.Run.active, false); eq(#g.attachCalls, 12); eq(g.autoSent, nil)
end)

test("run: Stash during an unanswered send keeps waiting instead of clearing the mail", function()
    local ns, g = fakeRun(herbs(14))
    ns.Run:Start()
    g.flush()
    ns.Run:OnSendMail()
    g.flush() -- times out
    local cleared = false
    local clear = ns.Run.api.ClearAttachments
    ns.Run.api.ClearAttachments = function() cleared = true; clear() end
    ns.Run:Start()
    eq(cleared, false); eq(#g.attached, 12); eq(ns.Run.state, "sending")
    -- The answer comes: the run carries on with mail 2.
    g.bags, g.attached = herbs(2), {}
    ns.Run.events.MAIL_SEND_SUCCESS()
    ns.Run.events.BAG_UPDATE_DELAYED()
    eq(ns.Run.state, "loaded"); eq(g.subject, "Stash 2/2")
end)

test("run: Stash after the longer wait also times out starts over normally", function()
    local ns, g = fakeRun(herbs(14))
    ns.Run:Start()
    g.flush()
    ns.Run:OnSendMail()
    g.flush() -- times out
    ns.Run:Start()
    g.flush() -- the longer wait times out too
    eq(ns.Run.state, "failed")
    ns.Run:Start() -- now it clears and reloads
    g.flush()
    eq(ns.Run.state, "loaded"); eq(#g.attachCalls, 24)
end)

test("run: each stack goes into its own attachment slot, 1 to n", function()
    local ns, g = fakeRun(herbs(5))
    ns.Run:Start()
    eq(#g.indexes, 5)
    for i = 1, 5 do eq(g.indexes[i], i, "slot " .. i) end
end)


-- Review fixes ---------------------------------------------------------------------

test("rules: BoE tools without a category of their own are kept", function()
    local R = load("Rules").Rules
    for _, id in ipairs({ 260811, 6206, 271965 }) do
        local a, d = R.Decide({ id = id, classID = 7, subClassID = 1 }, lists(), settings(), isSelf)
        eq(a, "keep", tostring(id)); eq(d, "tool")
    end
end)

test("rules: camping gear is kept, unless turned off", function()
    local R = load("Rules").Rules
    for _, item in ipairs({ { id = 4471, classID = 7, subClassID = 11 },   -- Flint and Tinder
        { id = 279981, classID = 0, subClassID = 8 },                       -- Basic Campfire Kit
        { id = 279978, classID = 0, subClassID = 8 },                       -- Camp Tent
        { id = 4470, classID = 7, subClassID = 11 } }) do                   -- Simple Wood
        local a, d = R.Decide(item, lists(), settings({ keepCamping = true }), isSelf)
        eq(a, "keep", tostring(item.id)); eq(d, "camping")
    end
    local a = R.Decide({ id = 4471, classID = 7, subClassID = 11 }, lists(), settings({ keepCamping = false }), isSelf)
    eq(a, "send")
end)

test("rules: weapons and armor are kept, unless turned off", function()
    local R = load("Rules").Rules
    for _, item in ipairs({ { id = 25, classID = 2, subClassID = 7 },     -- Worn Shortsword
        { id = 2370, classID = 4, subClassID = 2 } }) do                    -- Battered Leather Harness
        local a, d = R.Decide(item, lists(), settings(), isSelf)
        eq(a, "keep", tostring(item.id)); eq(d, "gear")
    end
    local a = R.Decide({ id = 25, classID = 2, subClassID = 7 }, lists(), settings({ keepGear = false }), isSelf)
    eq(a, "send")
    -- A fishing pole is still a tool.
    local _, d = R.Decide({ id = 6256, classID = 2, subClassID = 20 }, lists(), settings(), isSelf)
    eq(d, "tool")
end)

test("rules: grey items are kept, unless turned off or always sent", function()
    local R = load("Rules").Rules
    local junk = { id = 3300, classID = 15, subClassID = 0, quality = 0 } -- Rabbit's Foot
    local a, d = R.Decide(junk, lists(), settings(), isSelf)
    eq(a, "keep"); eq(d, "junk")
    eq((R.Decide(junk, lists(), settings({ keepJunk = false }), isSelf)), "send")
    eq((R.Decide(junk, lists({ send = { [3300] = true } }), settings(), isSelf)), "send")
    eq((R.Decide({ id = 765, classID = 7, subClassID = 9, quality = 1 }, lists(), settings(), isSelf)), "send")
end)

test("plan: refundable stacks are kept, with the reason", function()
    local P = load("Rules", "Plan").Plan
    local plan = P.Build({ { bag = 0, slot = 1, id = 2320, count = 5, classID = 7, subClassID = 5, name = "Thread", refundable = true } },
        lists(), settings(), isSelf)
    eq(plan.stackCount, 0); eq(plan.kept[1].reason, "refundable")
end)

test("plan: one destination however its name is capitalised", function()
    local P = load("Rules", "Plan").Plan
    local stacks = { { bag = 0, slot = 1, id = 765, classID = 7, subClassID = 9, name = "Peacebloom" },
        { bag = 0, slot = 2, id = 2589, classID = 7, subClassID = 5, name = "Linen" } }
    local plan = P.Build(stacks, lists({ routes = { { item = 2589, to = "bank alt" } } }), settings(), isSelf)
    eq(#plan.dests, 1); eq(plan.mailCount, 1)
end)

test("lists: always send and always keep move an item between the lists", function()
    local ns = load("Core", "Rules")
    ns.data = { keep = { [118] = true }, send = {}, routes = {}, chars = {} }
    ns.Lists.AlwaysSend(118)
    eq(ns.data.keep[118], nil); eq(ns.data.send[118], true)
    ns.Lists.AlwaysKeep(118)
    eq(ns.data.keep[118], true); eq(ns.data.send[118], nil)
end)

test("lists: a new route replaces the old one for the same item or category", function()
    local ns = load("Core", "Rules")
    ns.data = { keep = {}, send = {}, routes = {}, chars = {} }
    ns.Lists.SetRoute({ class = 7, subclass = 9, to = "A Alt" })
    ns.Lists.SetRoute({ item = 765, to = "B Alt" })
    ns.Lists.SetRoute({ class = 7, subclass = 9, to = "C Alt" })
    eq(#ns.data.routes, 2); eq(ns.data.routes[2].to, "C Alt")
    ns.Lists.RemoveRoute(ns.data.routes[1])
    eq(#ns.data.routes, 1); eq(ns.data.routes[1].to, "C Alt")
end)

test("names: a default must be a full name, or a first name only one known character has", function()
    UnitName = function() return "Me", "Self" end
    local ns = load("Core")
    UnitGUID = function() return "Player-1-0" end
    UnitFactionGroup = function() return "Alliance" end
    ns.data = { keep = {}, send = {}, routes = {}, chars = { [ns.GroupKey()] = { ["Bank Alt"] = true, ["Herb Guy"] = true, ["Herb Gal"] = true } } }
    eq(ns.ResolveName("bank alt"), "Bank Alt")
    eq(ns.ResolveName("Bank"), "Bank Alt")
    eq(ns.ResolveName("Herb"), nil)     -- two characters called Herb
    eq(ns.ResolveName("Nobody"), nil)   -- a first name alone
    eq(ns.ResolveName("New Person"), "New Person")
    eq(ns.ResolveName(""), nil)
end)

test("run: nothing is picked up while a spell waits for an item target", function()
    local ns, g = fakeRun(herbs(3))
    g.targeting = true
    ns.Run:Start()
    eq(#g.attachCalls, 0); eq(ns.Run.paused, "targeting")
    g.targeting = false
    ns.Run.events.CURRENT_SPELL_CAST_CHANGED()
    eq(#g.attachCalls, 3); eq(ns.Run.state, "loaded")
end)

test("run: a spell targeting after a send holds the next mail", function()
    local ns, g = fakeRun(herbs(14))
    ns.Run:Start(); g.flush()
    g.send()
    g.targeting = true
    ns.Run.events.BAG_UPDATE_DELAYED()
    eq(#g.attachCalls, 12)
    g.targeting = false
    ns.Run.events.CURRENT_SPELL_CAST_CHANGED()
    eq(#g.attachCalls, 14); eq(g.subject, "Stash 2/2")
end)

test("run: the button does nothing while a mail is being sent", function()
    local ns, g = fakeRun(herbs(14))
    ns.Run:Start(); g.flush()
    ns.Run:OnSendMail()
    local attached = #g.attached
    ns.Run:Start()
    eq(ns.Run.state, "sending"); eq(#g.attached, attached)
    ns.Run.events.MAIL_SEND_SUCCESS()
    eq(ns.Run.state, "waiting"); eq(ns.Run.sentTo["Bank Alt"], 1)
    ns.Run:Start()
    eq(ns.Run.state, "waiting")
end)

test("run: a Send during a reload adopts that mail and never loads over it", function()
    local ns, g = fakeRun(herbs(14))
    ns.Run:Start(); g.flush()
    ns.Run:Toggle(765, true) -- any edit while loaded reloads
    eq(ns.Run.state, "loading")
    ns.Run:OnSendMail()
    eq(ns.Run.state, "sending")
    local calls = #g.attachCalls
    g.flush()
    eq(#g.attachCalls, calls); eq(ns.Run.state ~= "loaded", true) -- (the fake's timers include the send timeout)
end)

test("run: attachments that won't clear stop the run instead of retrying forever", function()
    local ns, g = fakeRun(herbs(3))
    g.attached = { g.bags[1] }
    g.stuckAttach = true
    ns.Run:Start()
    for _ = 1, 50 do g.flush() end
    eq(ns.Run.state, "stuck"); eq(#g.timers, 0)
end)

test("run: the next mail waits while bag slots are still locked", function()
    local ns, g = fakeRun(herbs(3))
    g.locked = true
    ns.Run:Start()
    eq(#g.attachCalls, 0); eq(ns.Run.state, "loading")
    g.locked = false
    g.flush()
    eq(#g.attachCalls, 3)
end)

test("run: the money box is emptied when a run starts", function()
    local ns, g = fakeRun(herbs(3))
    ns.Run:Start()
    eq(g.moneyReset, true)
end)

test("run: nothing happens from a reply", function()
    local ns, g = fakeRun(herbs(3))
    g.reply = true
    ns.Run:Start()
    eq(#g.attachCalls, 0); eq(ns.Run.active, false)
end)

test("run: a reload after the last send ends as done", function()
    local ns, g = fakeRun(herbs(3))
    ns.Run:Start(); g.flush()
    g.send()
    g.attached = { { bag = 9, slot = 9, id = 1 } } -- a stray attachment
    ns.Run.events.BAG_UPDATE_DELAYED()
    g.flush()
    eq(ns.Run.state, "done")
end)

test("run: a refused mail in combat doesn't stay 'ready to send'", function()
    local ns, g = fakeRun(herbs(2), { [765] = true })
    ns.Run:Start()
    g.combat = true
    g.flush()
    eq(ns.Run.paused, "combat"); eq(ns.Run.state ~= "loaded", true)
end)

test("run: a declined send confirmation fails the mail at once", function()
    local ns, g = fakeRun(herbs(3))
    ns.Run:Start(); g.flush()
    ns.Run:OnSendMail()
    ns.Run.events.SECURE_TRANSFER_CANCEL()
    eq(ns.Run.state, "failed"); eq(ns.Run.timedOut, false)
end)

-- Send requested -----------------------------------------------------------------

local function counts(list)
    local out = {}
    for i, s in ipairs(list) do out[i] = s.count end
    return table.concat(out, ",")
end

test("split: exact from whole stacks", function()
    local S = load("Split").Split
    local picked, split = S.Pick({ stack(30, 10), stack(30, 5), stack(30, 3) }, 8)
    eq(counts(picked), "5,3"); eq(split, nil)
end)

test("split: remainder from the smallest larger stack", function()
    local S = load("Split").Split
    local big = stack(30, 20)
    local picked, split = S.Pick({ big, stack(30, 7) }, 9)
    eq(counts(picked), "7"); eq(split.stack, big); eq(split.count, 2)
end)

test("split: not enough", function()
    local S = load("Split").Split
    local picked, split = S.Pick({ stack(30, 3) }, 5)
    eq(counts(picked), "3"); eq(split, nil)
end)

test("requested: plan batches exact stacks per recipient", function()
    local P = load("Rules", "Split", "Plan").Plan
    local plan = P.BuildRequested({ stack(30, 5), stack(30, 3), stack(765, 20) },
        { { itemID = 30, count = 8, toName = "Ana Smith", bags = 8, bank = 0, mail = 0, crafted = 0 } })
    eq(#plan.batches, 1); eq(plan.batches[1].dest, "Ana Smith"); eq(#plan.batches[1].stacks, 2)
    eq(#plan.splits, 0); eq(#plan.missing, 0)
end)

test("requested: split needs a free slot", function()
    UnitGUID = function() return "Player-1-1" end
    CraftPlannerAPI = { Sends = function()
        return { { itemID = 30, count = 9, toName = "Ana Smith", to = "Player-1-2", bags = 9, bank = 0, mail = 0, crafted = 0 } }
    end }
    local ns, g = fakeRun({ { bag = 0, slot = 1, id = 30, count = 20, classID = 7, subClassID = 9, name = "Thirty" } })
    ns.Run:StartRequested()
    CraftPlannerAPI = nil
    eq(#g.splits, 1); eq(#g.attachCalls, 0)
    eq(ns.Run.state, "stuck"); eq(ns.Run.stuckReason:find("free bag slot") ~= nil, true)
end)

test("requested: a split's leftover serves the next recipient", function()
    local P = load("Rules", "Split", "Plan").Plan
    local plan = P.BuildRequested({ stack(30, 20), stack(30, 7) }, {
        { itemID = 30, count = 9, toName = "Ana Smith" }, { itemID = 30, count = 3, toName = "Bo Jones" } })
    eq(#plan.missing, 0); eq(plan.mailCount, 2); eq(#plan.splits, 2); eq(#plan.batches, 0)
end)

test("requested: split, split, then one mail per recipient, nothing twice", function()
    UnitGUID = function() return "Player-1-1" end
    CraftPlannerAPI = { Sends = function()
        return { { itemID = 30, count = 9, toName = "Ana Smith" }, { itemID = 30, count = 3, toName = "Bo Jones" } }
    end }
    local function s30(slot, count) return { bag = 0, slot = slot, id = 30, count = count, classID = 7, subClassID = 9, name = "Thirty" } end
    local ns, g = fakeRun({ s30(1, 20), s30(2, 7) })
    g.freeSlot = true
    ns.Run:StartRequested()
    eq(ns.Run.state, "splitting"); eq(g.splits[1][3], 2)
    g.bags[1].count = 18; table.insert(g.bags, s30(3, 2))
    ns.Run.events.BAG_UPDATE_DELAYED()
    eq(ns.Run.state, "splitting"); eq(g.splits[2][3], 3)
    g.bags[1].count = 15; table.insert(g.bags, s30(4, 3))
    ns.Run.events.BAG_UPDATE_DELAYED()
    eq(g.name, "Ana Smith"); eq(g.subject, "Requested 1/1"); eq(#g.attachCalls, 2)
    g.send(); ns.Run.events.BAG_UPDATE_DELAYED() -- the queue still lists both: the run's own list doesn't
    eq(g.name, "Bo Jones"); eq(#g.attachCalls, 3)
    g.send(); ns.Run.events.BAG_UPDATE_DELAYED()
    CraftPlannerAPI = nil
    eq(ns.Run.state, "done"); eq(#g.bags, 1); eq(g.bags[1].count, 15)
end)

-- Withdraw ---------------------------------------------------------------------

local function ask(count, bags, bank) return { { itemID = 30, count = count, bags = bags or 0, bank = bank or count } } end

test("withdraw: exact amounts, splitting one stack", function()
    local ns = load("Split", "Withdraw")
    local moves, reason = ns.Withdraw.Plan({ { bag = 6, slot = 1, id = 30, count = 20 }, { bag = 6, slot = 2, id = 30, count = 5 } },
        { [30] = 2 }, ask(12), 5)
    eq(reason, nil); eq(#moves, 2)
    eq(moves[1].slot, 2); eq(moves[1].count, 5); eq(moves[1].split, false)
    eq(moves[2].slot, 1); eq(moves[2].count, 5); eq(moves[2].split, true)
end)

test("withdraw: nothing when bags cover it", function()
    local ns = load("Split", "Withdraw")
    local moves, reason = ns.Withdraw.Plan({ { bag = 6, slot = 1, id = 30, count = 20 } }, { [30] = 12 }, ask(12), 5)
    eq(#moves, 0); eq(reason, nil)
end)

test("withdraw: no free slot stops with reason", function()
    local ns = load("Split", "Withdraw")
    local moves, reason = ns.Withdraw.Plan({ { bag = 6, slot = 1, id = 30, count = 20 } }, {}, ask(12), 0)
    eq(#moves, 0); eq(reason, "Not enough free bag space")
end)

test("requested: the character's own queued reagents are never withdrawn short or mailed", function()
    -- Own queue needs 10 of item 30; 10 in bags, 30 in the bank are asked for by Ana.
    local ns = load("Rules", "Split", "Plan", "Withdraw")
    local sends = { { itemID = 30, count = 30, toName = "Ana Smith", bags = 0, bank = 30, mail = 0 } }
    local moves = ns.Withdraw.Plan({ { bag = 6, slot = 1, id = 30, count = 20 }, { bag = 6, slot = 2, id = 30, count = 10 } },
        { [30] = 10 }, sends, 5, { [30] = 10 })
    local moved = 0
    for _, m in ipairs(moves) do moved = moved + m.count end
    eq(moved, 30)
    -- Withdrawn: 40 in bags, 30 go.
    local plan = ns.Plan.BuildRequested({ stack(30, 10), stack(30, 20), stack(30, 10) }, sends, { [30] = 10 })
    local sent = 0
    for _, b in ipairs(plan.batches) do
        for _, s in ipairs(b.stacks) do sent = sent + s.count end
    end
    eq(sent, 30); eq(#plan.missing, 0)
    -- Not withdrawn: only the own 10 in bags, so nothing goes.
    plan = ns.Plan.BuildRequested({ stack(30, 10) }, sends, { [30] = 10 })
    eq(#plan.batches, 0); eq(#plan.splits, 0); eq(plan.missing[1].count, 30)
end)

test("button labels name the recipients", function()
    local P = load("Rules", "Split", "Plan").Plan
    local plan = P.BuildRequested({ stack(30, 5), stack(765, 20) }, {
        { itemID = 30, count = 5, toName = "Ana Smith", bags = 5, bank = 0, mail = 0, crafted = 0 },
        { itemID = 765, count = 20, toName = "Bo Lund", bags = 20, bank = 0, mail = 0, crafted = 0 },
        { itemID = 999, count = 1, toName = "Cy Dahl", bags = 0, bank = 0, mail = 0, crafted = 0 },
    })
    eq(table.concat(plan.destNames, ","), "Ana Smith,Bo Lund", "only recipients something goes to")
    eq(P.SendLabel({ "Ana Smith" }, 1), "Send to Ana Smith (1)")
    eq(P.SendLabel({ "Ana Smith", "Bo Lund" }, 3), "Send to 2 characters (3)")
    eq(P.SendLabel({}, 0, "Bank Alt"), "Send to Bank Alt (0)", "fallback recipient")
    eq(P.SendLabel({}, 0), "Send (0)")
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
