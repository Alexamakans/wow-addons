-- The stash run: load a batch into the Send Mail tab, wait for the player's Send,
-- then load the next one once the bags have settled. Every game call goes through
-- Run.api so the offline tests can drive it.
local _, ns = ...

local Run = {
    state = "idle",   -- idle | loading | loaded | splitting | sending | waiting | failed | stuck | done
    mode = "stash",   -- stash: Mail items; requested: Send requested (what the craft queue asked for)
    active = false,
    loading = false,  -- true while we change the mail ourselves
    skipped = {},     -- itemID → true: unticked for this mailbox visit
    unmailable = {},  -- itemID → true: refused to attach this session
    listeners = {},
    sentTo = {},      -- destination → mails sent this run, for the subject numbers
    events = {},
}
ns.Run = Run

local OURS = { "^Stash %d+/%d+$", "^Requested %d+/%d+$" }
local SUBJECT = { stash = "Stash %d/%d", requested = "Requested %d/%d" }
local CHECK_DELAY = 0.5   -- seconds between checks of what really got attached
local MAX_CHECKS = 6      -- give up waiting on in-flight attachments after this many
local SEND_TIMEOUT = 15   -- seconds without MAIL_SEND_SUCCESS/MAIL_FAILED before a send counts as failed
local EXTRA_WAIT = 30     -- Stash after a timeout waits this much longer for that send's answer
local SETTLE_FALLBACK = 1 -- seconds to wait for a bag update after a send
local RELOAD_DELAY = 0.3  -- seconds between clearing the attachments and loading again
local MAX_RELOADS = 10    -- attachments that won't clear (or bags that stay locked) stop the run

Run.api = {
    ReadBags = function() return ns.Bags.Read() end,
    -- Pick the stack up and drop it into attachment slot index. Unlike UseContainerItem,
    -- a pickup can never use or equip the item; a refused drop leaves it on the cursor,
    -- and ClearCursor puts it back in its bag slot.
    Attach = function(bag, slot, index)
        -- A pickup while a spell waits for an item target could cast it on the item.
        if SpellIsTargeting and SpellIsTargeting() then return end
        ClearCursor()
        C_Container.PickupContainerItem(bag, slot)
        if not CursorHasItem() then return end
        ClickSendMailItemButton(index)
        if CursorHasItem() then ClearCursor() end
    end,
    ClearAttachments = function()
        for i = 1, ATTACHMENTS_MAX_SEND or 12 do
            if HasSendMailItem(i) then ClickSendMailItemButton(i, true) end
        end
    end,
    AttachedCount = function()
        local n = 0
        for i = 1, ATTACHMENTS_MAX_SEND or 12 do
            if HasSendMailItem(i) then n = n + 1 end
        end
        return n
    end,
    -- A planned stack that isn't attached: "refused" (still in its slot, unlocked),
    -- "pending" (locked: on its way in) or "gone".
    SlotState = function(bag, slot, id)
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if not info or info.itemID ~= id then return "gone" end
        return info.isLocked and "pending" or "refused"
    end,
    -- itemID → number of attachment slots holding it.
    AttachedCounts = function()
        local ids = {}
        for i = 1, ATTACHMENTS_MAX_SEND or 12 do
            local _, id = GetSendMailItem(i)
            if id then ids[id] = (ids[id] or 0) + 1 end
        end
        return ids
    end,
    -- The game puts the cursor in To: after every send; a stray key would then type there.
    SetName = function(text)
        SendMailNameEditBox:SetText(text)
        SendMailNameEditBox:ClearFocus()
    end,
    SetSubject = function(text) SendMailSubjectEditBox:SetText(text) end,
    GetSubject = function() return SendMailSubjectEditBox:GetText() end,
    After = function(seconds, fn) C_Timer.After(seconds, fn) end,
    InCombat = function() return InCombatLockdown() end,
    -- Attachments only make sense with the Send Mail tab up.
    CanAttach = function() return SendMailFrame and SendMailFrame:IsVisible() and true or false end,
    -- As the Send button does: it is disabled until the game answers.
    Send = function()
        SendMailMailButton:Disable()
        SendMailFrame_SendMail()
    end,
    Targeting = function() return SpellIsTargeting and SpellIsTargeting() or false end,
    IsReply = function() return SendMailFrame and SendMailFrame.sendMode == "reply" or false end,
    -- Typed gold (or a C.O.D. amount, which turns into gold once the attachments are
    -- cleared) must never ride along: empty the box and pick Send Money.
    ResetMoney = function()
        if MoneyInputFrame_ResetMoney and SendMailMoney then MoneyInputFrame_ResetMoney(SendMailMoney) end
        if SendMailRadioButton_OnClick then SendMailRadioButton_OnClick(1) end
    end,
    -- Whether any bag slot is still locked (an attachment on its way back, say).
    AnyLocked = function()
        for _, bag in ipairs(ns.Bags.IDs()) do
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.isLocked then return true end
            end
        end
        return false
    end,
    -- Splits count off the stack onto the cursor.
    Split = function(bag, slot, count) C_Container.SplitContainerItem(bag, slot, count) end,
    -- Drops the cursor's item into a free bag slot; with none, puts it back and returns false.
    PickupTo = function()
        local bag, slot = ns.Bags.FreeSlot()
        if not bag then
            ClearCursor()
            return false
        end
        C_Container.PickupContainerItem(bag, slot)
        return true
    end,
}

function Run.OnChange(fn) Run.listeners[#Run.listeners + 1] = fn end

local function notify()
    for _, fn in ipairs(Run.listeners) do fn(Run) end
end

local function setState(state)
    Run.state = state
    if state == "failed" or state == "stuck" or state == "done" or state == "idle" then Run.active = false end
    notify()
end

-- Runs fn while our own edits are not treated as the player's.
local function quietly(fn)
    Run.loading = true
    local ok, err = pcall(fn)
    Run.loading = false
    if not ok then error(err, 0) end
end

-- The wait after one particular send or split; timers from earlier ones do nothing.
-- After a split the run carries on as it was (before or after its first mail).
local function settle(token)
    if Run.waitToken ~= token then return end
    if Run.state == "waiting" then
        Run:LoadNext(true)
    elseif Run.state == "splitting" then
        Run:LoadNext(Run.splitFromWaiting)
    end
end

-- What this character's own craft queue takes from its bags: { [itemID] = count }.
function Run.Needed()
    local api = CraftPlannerAPI
    if not (api and api.Needed) then return {} end
    return api.Needed(UnitGUID and UnitGUID("player")) or {}
end

-- What the craft queue wants kept: this character's own crafting needs, and what
-- it has been asked to send to others. { [itemID] = {count, reason} }.
function Run.Reserved()
    local reserved = {}
    local api = CraftPlannerAPI
    if not api then return reserved end
    local me = UnitGUID and UnitGUID("player")
    for id, count in pairs(Run.Needed()) do
        if count > 0 then reserved[id] = { count = count, reason = "queued for crafting" } end
    end
    if api.Sends then
        local asked = {}
        for _, row in ipairs(api.Sends(me) or {}) do
            local a = asked[row.itemID]
            if not a then
                a = { count = 0, name = row.toName }
                asked[row.itemID] = a
            end
            a.count = a.count + (row.count or 0)
        end
        for id, a in pairs(asked) do
            local r = reserved[id]
            if r then
                r.count = r.count + a.count
            else
                reserved[id] = { count = a.count, reason = "requested by " .. (a.name or "another character") }
            end
        end
    end
    return reserved
end

-- What the craft queue asks this character to send. A requested run works from the
-- list as it was when it started, less what it has sent since: the queue only catches
-- up with a sent mail a moment later, and must not get the same items twice. A finished
-- run keeps that list until the queue's next change.
function Run:Sends()
    if self.mode == "requested" and self.requested and (self.active or self.state == "done") then
        return self.requested
    end
    local api = CraftPlannerAPI
    if not (api and api.Sends) then return {} end
    return api.Sends(UnitGUID and UnitGUID("player")) or {}
end

-- A fresh plan of the given mode ("stash" or "requested") for the current bags.
function Run:BuildPlan(mode)
    if mode == "requested" then
        local sends = self:Sends()
        if #sends == 0 then return ns.Plan.BuildRequested({}, {}) end
        local stacks = {}
        for _, s in ipairs(self.api.ReadBags()) do
            if not self.unmailable[s.id] then stacks[#stacks + 1] = s end
        end
        return ns.Plan.BuildRequested(stacks, sends, Run.Needed())
    end
    return ns.Plan.Build(self.api.ReadBags(), ns.data, ns.settings, ns.IsSelf, self.skipped, self.unmailable,
        Run.Reserved())
end

-- The plan for the run's mode, the current bags, lists and choices.
function Run:Plan()
    self.plan = self:BuildPlan(self.mode)
    return self.plan
end

-- The plan to show for a mode (default stash): the run's own while it is under way,
-- else fresh from the bags.
function Run:CurrentPlan(mode)
    mode = mode or "stash"
    if mode ~= self.mode then return self:BuildPlan(mode) end
    if not self.active or not self.plan then return self:Plan() end
    return self.plan
end

-- Clears the attachments, then loads once they have unlocked. A newer call replaces
-- an older pending one, so quick clicks load only once. After MAX_RELOADS in a row
-- without a load (attachments that won't clear, bags that stay locked) the run stops.
-- fromWaiting: a mail of this run has been sent.
function Run:ClearAndLoad(fromWaiting)
    self.checkToken = nil
    self.reloads = (self.reloads or 0) + 1
    if self.reloads > MAX_RELOADS then
        self.pendingLoad = nil
        self.stuckReason = "locked"
        setState("stuck")
        return
    end
    local token = {}
    self.pendingLoad = token
    quietly(function() self.api.ClearAttachments() end)
    setState("loading")
    self.api.After(RELOAD_DELAY, function()
        if self.pendingLoad ~= token then return end
        self.pendingLoad = nil
        self:LoadNext(fromWaiting)
    end)
end

-- Why nothing may be attached right now: "combat", "targeting" or nil.
function Run:PauseReason()
    if self.api.InCombat() then return "combat" end
    if self.api.Targeting() then return "targeting" end
end

-- Loads the first batch of a fresh plan. fromWaiting: this follows a sent mail.
function Run:LoadNext(fromWaiting)
    -- Never while a mail is on its way: its answer decides what comes next.
    if not self.active or self.state == "sending" then return end
    self.pendingLoad = nil
    if not self.api.CanAttach() then
        self:Cancel()
        return
    end
    local why = self:PauseReason()
    if why then
        -- Picked up again when combat or the targeting cursor ends.
        self.paused, self.pausedFromWaiting = why, fromWaiting
        if self.state ~= "waiting" then self.state = "idle" end
        self.batch = nil
        notify()
        return
    end
    self.paused = false
    if self.api.AttachedCount() > 0 or self.api.AnyLocked() then
        -- Something is still attached (a stray click or a late clear), or on its way
        -- back to the bags: start this one over once it has settled.
        self:ClearAndLoad(fromWaiting)
        return
    end
    local plan = self:Plan()
    if plan.splits and plan.splits[1] then
        self:SplitNext(plan.splits[1], fromWaiting)
        return
    end
    local batch = plan.batches[1]
    if not batch then
        setState(fromWaiting and "done" or "idle")
        return
    end
    local sent = self.sentTo[batch.dest] or 0
    self.number, self.total = sent + batch.index, sent + batch.total
    quietly(function()
        self.api.SetName(batch.dest)
        local subject = self.api.GetSubject() or ""
        if subject == "" or subject:match(OURS[1]) or subject:match(OURS[2]) then
            self.api.SetSubject(SUBJECT[self.mode]:format(self.number, self.total))
        end
        for i, s in ipairs(batch.stacks) do self.api.Attach(s.bag, s.slot, i) end
    end)
    self.batch = batch
    self.reloads = 0
    self.sentBefore = self.sentBefore or fromWaiting
    setState("loaded")
    self:ScheduleCheck(fromWaiting, 1)
end

-- Splits the exact count off a stack into a free bag slot, then plans again once the
-- bags have settled. One split per settle.
function Run:SplitNext(split, fromWaiting)
    local placed
    quietly(function()
        self.api.Split(split.bag, split.slot, split.count)
        placed = self.api.PickupTo()
    end)
    self.batch = nil
    if not placed then
        self.stuckReason = "Needs a free bag slot to split a stack"
        setState("stuck")
        return
    end
    local token = {}
    self.waitToken = token
    self.splitFromWaiting = fromWaiting
    setState("splitting")
    self.api.After(SETTLE_FALLBACK, function() settle(token) end)
end

function Run:ScheduleCheck(fromWaiting, attempt)
    local token = {}
    self.checkToken = token
    self.api.After(CHECK_DELAY, function()
        if self.checkToken ~= token then return end
        self:CheckAttached(fromWaiting, attempt)
    end)
end

-- Checks the loaded batch, stack by stack. Items the game refused (still in their
-- slot, unlocked) are never planned again this session; ones on their way in
-- (locked) are waited for. A stack that neither attached nor stayed put means the
-- game did something else with it, so the run stops rather than try again.
function Run:CheckAttached(fromWaiting, attempt)
    if not self.active or self.state ~= "loaded" or not self.batch then return end
    attempt = attempt or 1
    local attached = self.api.AttachedCounts()
    local planned, stacksOf = {}, {}
    for _, s in ipairs(self.batch.stacks) do
        planned[s.id] = (planned[s.id] or 0) + 1
        stacksOf[s.id] = stacksOf[s.id] or {}
        table.insert(stacksOf[s.id], s)
    end
    local refused, pending, unexplained, anyAttached = {}, false, false, false
    for id, n in pairs(planned) do
        local got = attached[id] or 0
        if got > 0 then anyAttached = true end
        if got < n then
            local isRefused, isPending = false, false
            for _, s in ipairs(stacksOf[id]) do
                local state = self.api.SlotState(s.bag, s.slot, s.id)
                if state == "refused" then isRefused = true elseif state == "pending" then isPending = true end
            end
            if isRefused then
                refused[id] = true
            elseif isPending then
                pending = true
            else
                unexplained = true
            end
        end
    end
    if pending and not unexplained and attempt < MAX_CHECKS then
        self:ScheduleCheck(fromWaiting, attempt + 1)
        return
    end
    for id in pairs(refused) do self.unmailable[id] = true end
    if pending or unexplained then
        -- Not everything is accounted for: leave this mail as it is for the player.
        setState("stuck")
        return
    end
    if not anyAttached then
        -- Everything was refused: those are now skipped, so the next plan is smaller.
        self:LoadNext(fromWaiting)
        return
    end
    -- Only mails after the first go out by themselves; the player always sends the first.
    if self.sentBefore and ns.settings.autoSend then self.api.Send() end
end

-- A requested mail went out: what it held is no longer asked for in this run.
function Run:TakeOffRequested(batch)
    for _, s in ipairs(batch.stacks) do
        local left = s.count or 1
        for _, r in ipairs(self.requested or {}) do
            if left <= 0 then break end
            if r.itemID == s.id and ns.SameName(r.toName, batch.dest) and r.count > 0 then
                local n = math.min(left, r.count)
                r.count, left = r.count - n, left - n
            end
        end
    end
end

-- Marks the run as sending and fails it if no answer comes in time. final: this was
-- already the extra wait, so a late answer is no longer expected.
function Run:AwaitAnswer(seconds, final)
    local token = {}
    self.sendToken = token
    setState("sending")
    -- A send the game never answers would otherwise sit at "Sending…" forever.
    self.api.After(seconds, function()
        if self.sendToken ~= token or self.state ~= "sending" then return end
        self.timedOut = not final
        setState("failed")
    end)
end

-- Starts a run of the given mode, or picks up an unanswered send's wait.
function Run:Begin(mode)
    if self.api.IsReply() then return end
    -- A mail on its way (or just sent): its answer decides what comes next.
    if self.active and (self.state == "sending" or self.state == "waiting" or self.state == "loading"
        or self.state == "splitting") then return end
    if self.timedOut and self.state == "failed" then
        -- The last send may still be on its way: wait for its answer rather than
        -- clear a mail that is being sent.
        self.active = true
        self.timedOut = false
        self:Plan()
        self:AwaitAnswer(EXTRA_WAIT, true)
        return
    end
    self.mode = mode
    self.requested = nil
    if mode == "requested" then
        -- A copy: sent mails are taken off it as the run goes.
        local list = {}
        for _, r in ipairs(self:Sends()) do
            list[#list + 1] = { itemID = r.itemID, count = r.count, toName = r.toName, bank = r.bank }
        end
        self.requested = list
    end
    self.active = true
    self.timedOut = false
    self.sendToken, self.waitToken = nil, nil
    self.state = "idle"
    self.sentBefore = false
    self.sentTo = {}
    self.reloads = 0
    self.stuckReason = nil
    self.api.ResetMoney()
    self:Plan()
    self:LoadNext(false)
end

-- What the Mail items button does.
function Run:Start() self:Begin("stash") end

-- What the Send requested button does: mail exactly what the craft queue asked for.
function Run:StartRequested() self:Begin("requested") end

-- Re-plans after a list edit or an untick; a loaded batch is reloaded.
function Run:Refresh()
    if self.active and (self.state == "loaded" or self.state == "loading") and not self.loading then
        self.reloads = 0
        self:ClearAndLoad(next(self.sentTo) ~= nil)
    else
        self:Plan()
        notify()
    end
end

function Run:Toggle(id, on)
    self.skipped[id] = (not on) or nil
    self:Refresh()
end

function Run:Cancel()
    self.checkToken = nil
    self.timedOut = false
    self.pendingLoad = nil
    self.paused = false
    self.active = false
    self.mode = "stash"
    self.requested = nil
    self:Plan()
    setState("idle")
end

-- Hooks: the player's own edits end the run, and also end any wait for a
-- timed-out send's answer (a later success is then not the run's).
function Run:OnNameChanged(userInput)
    if self.loading or not userInput then return end
    self.timedOut = false
    if self.active then self:Cancel() end
end

function Run:OnAttachClick()
    if self.loading then return end
    self.timedOut = false
    if self.active then self:Cancel() end
end

function Run:OnSendMail()
    if not (self.active and (self.state == "loaded" or self.state == "loading")) then
        -- Someone else's mail: a success that follows is not the run's.
        self.timedOut = false
        return
    end
    -- Sent in the middle of a reload: this mail is the run's now, and the reload is off.
    self.checkToken, self.pendingLoad = nil, nil
    self.timedOut = false
    self:AwaitAnswer(SEND_TIMEOUT, false)
end

function Run.events.MAIL_SEND_SUCCESS()
    local late = Run.state == "failed" and Run.timedOut
    if not ((Run.active and Run.state == "sending") or late) then return end
    -- A success after the timeout: the mail did go, so the run carries on.
    Run.active = true
    Run.timedOut = false
    Run.sendToken = nil
    if Run.batch then
        Run.sentTo[Run.batch.dest] = (Run.sentTo[Run.batch.dest] or 0) + 1
        if Run.mode == "requested" then Run:TakeOffRequested(Run.batch) end
    end
    local token = {}
    Run.waitToken = token
    setState("waiting")
    Run.api.After(SETTLE_FALLBACK, function() settle(token) end)
end

function Run.events.BAG_UPDATE_DELAYED() settle(Run.waitToken) end

-- Only a mail being sent can fail; anything else (a refused attachment, say) is
-- left to the attach check, so Stash never re-attaches the same refusal forever.
function Run.events.MAIL_FAILED()
    Run.timedOut = false
    if Run.active and Run.state == "sending" then setState("failed") end
end

-- The game's "send to a stranger?" confirmation was declined: no MAIL_FAILED follows.
function Run.events.SECURE_TRANSFER_CANCEL()
    if Run.active and Run.state == "sending" then
        Run.timedOut = false
        setState("failed")
    end
end

function Run.events.MAIL_CLOSED()
    Run:Cancel()
    Run.skipped = {}
end

-- A paused run carries on once combat or the targeting cursor is over.
local function resume()
    if Run.active and Run.paused then Run:LoadNext(Run.pausedFromWaiting or Run.state == "waiting" or Run.sentBefore) end
end
Run.events.PLAYER_REGEN_ENABLED = resume
Run.events.CURRENT_SPELL_CAST_CHANGED = resume

ns.OnLoaded(function()
    if SendMailFrame and SendMailFrame.HookScript then
        SendMailFrame:HookScript("OnHide", function() Run:Cancel() end)
    end
    if SendMailNameEditBox and SendMailNameEditBox.HookScript then
        SendMailNameEditBox:HookScript("OnTextChanged", function(_, userInput) Run:OnNameChanged(userInput) end)
    end
end)

-- A stable text for a reserved set, to tell whether it changed.
local function signature(reserved)
    local parts = {}
    for id, r in pairs(reserved) do parts[#parts + 1] = ("%d:%d:%s"):format(id, r.count, r.reason) end
    table.sort(parts)
    return table.concat(parts, "|")
end

-- The craft queue changed: re-plan, but only between runs and only if what it
-- reserves differs. Attaching moves bags, which makes CraftPlanner recompute and
-- call back; acting on that mid-run would reload the mail again and again.
local lastReserved = ""
ns.OnLoaded(function()
    if CraftPlannerAPI and CraftPlannerAPI.OnChange then
        CraftPlannerAPI.OnChange(function()
            if not Run.active and Run.state == "done" and Run.mode == "requested" and Run.requested then
                -- The queue has caught up with what the finished run sent: use its list again.
                Run.requested = nil
                if SendMailFrame and SendMailFrame:IsVisible() then
                    lastReserved = signature(Run.Reserved())
                    Run:Refresh()
                end
                return
            end
            if Run.active or not (SendMailFrame and SendMailFrame:IsVisible()) then return end
            local sig = signature(Run.Reserved())
            if sig == lastReserved then return end
            lastReserved = sig
            Run:Refresh()
        end)
    end
end)

for event, fn in pairs(Run.events) do
    ns.On(event, function(...) fn(...) end)
end

if hooksecurefunc then
    hooksecurefunc("SendMail", function() Run:OnSendMail() end)
    hooksecurefunc("ClickSendMailItemButton", function() Run:OnAttachClick() end)
    -- Right-clicking a bag item attaches it while the Send Mail tab is up.
    if C_Container and C_Container.UseContainerItem then
        pcall(hooksecurefunc, C_Container, "UseContainerItem", function()
            if SendMailFrame and SendMailFrame:IsVisible() then Run:OnAttachClick() end
        end)
    end
end
