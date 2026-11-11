-- The stash run: load a batch into the Send Mail tab, wait for the player's Send,
-- then load the next one once the bags have settled. Every game call goes through
-- Run.api so the offline tests can drive it.
local _, ns = ...

local Run = {
    state = "idle",   -- idle | loaded | sending | waiting | failed | done
    active = false,
    loading = false,  -- true while we change the mail ourselves
    skipped = {},     -- itemID → true: unticked for this mailbox visit
    unmailable = {},  -- itemID → true: refused to attach this session
    listeners = {},
    sentTo = {},      -- destination → mails sent this run, for the subject numbers
    events = {},
}
ns.Run = Run

local OURS = "^Stash %d+/%d+$"
local CHECK_DELAY = 0.5   -- seconds between checks of what really got attached
local MAX_CHECKS = 6      -- give up waiting on in-flight attachments after this many
local SETTLE_FALLBACK = 1 -- seconds to wait for a bag update after a send

Run.api = {
    ReadBags = function() return ns.Bags.Read() end,
    Attach = function(bag, slot) C_Container.UseContainerItem(bag, slot) end,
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
    AttachedIDs = function()
        local ids = {}
        for i = 1, ATTACHMENTS_MAX_SEND or 12 do
            local _, id = GetSendMailItem(i)
            if id then ids[id] = true end
        end
        return ids
    end,
    SetName = function(text) SendMailNameEditBox:SetText(text) end,
    SetSubject = function(text) SendMailSubjectEditBox:SetText(text) end,
    GetSubject = function() return SendMailSubjectEditBox:GetText() end,
    After = function(seconds, fn) C_Timer.After(seconds, fn) end,
    InCombat = function() return InCombatLockdown() end,
    -- UseContainerItem only attaches while the Send Mail tab is up; otherwise it uses the item.
    CanAttach = function() return SendMailFrame and SendMailFrame:IsVisible() and true or false end,
    Send = function() SendMailFrame_SendMail() end,
}

function Run.OnChange(fn) Run.listeners[#Run.listeners + 1] = fn end

local function notify()
    for _, fn in ipairs(Run.listeners) do fn(Run) end
end

local function setState(state)
    Run.state = state
    if state == "failed" or state == "done" or state == "idle" then Run.active = false end
    notify()
end

-- Runs fn while our own edits are not treated as the player's.
local function quietly(fn)
    Run.loading = true
    local ok, err = pcall(fn)
    Run.loading = false
    if not ok then error(err, 0) end
end

-- The plan for the current bags, lists and choices.
function Run:Plan()
    self.plan = ns.Plan.Build(self.api.ReadBags(), ns.data, ns.settings, ns.IsSelf, self.skipped, self.unmailable)
    return self.plan
end

-- The plan to show: fresh from the bags unless a run is under way.
function Run:CurrentPlan()
    if not self.active or not self.plan then return self:Plan() end
    return self.plan
end

-- Clears the attachments, then loads once they have unlocked. A newer call replaces
-- an older pending one, so quick clicks load only once.
function Run:ClearAndLoad()
    self.checkToken = nil
    local token = {}
    self.pendingLoad = token
    quietly(function() self.api.ClearAttachments() end)
    self.api.After(0.3, function()
        if self.pendingLoad ~= token then return end
        self.pendingLoad = nil
        self:LoadNext(false)
    end)
end

-- Loads the first batch of a fresh plan. fromWaiting: this follows a sent mail.
function Run:LoadNext(fromWaiting)
    if not self.active then return end
    self.pendingLoad = nil
    if not self.api.CanAttach() then
        self:Cancel()
        return
    end
    if self.api.InCombat() then
        self.paused = true
        notify()
        return
    end
    self.paused = false
    local plan = self:Plan()
    local batch = plan.batches[1]
    if not batch then
        setState(fromWaiting and "done" or "idle")
        return
    end
    if self.api.AttachedCount() > 0 then
        -- Something is still attached (a stray click or a late clear): start this one over.
        self:ClearAndLoad()
        return
    end
    local sent = self.sentTo[batch.dest] or 0
    self.number, self.total = sent + batch.index, sent + batch.total
    quietly(function()
        self.api.SetName(batch.dest)
        local subject = self.api.GetSubject() or ""
        if subject == "" or subject:match(OURS) then
            self.api.SetSubject(("Stash %d/%d"):format(self.number, self.total))
        end
        for _, s in ipairs(batch.stacks) do self.api.Attach(s.bag, s.slot) end
    end)
    self.batch = batch
    self.sentBefore = self.sentBefore or fromWaiting
    setState("loaded")
    self:ScheduleCheck(fromWaiting, 1)
end

function Run:ScheduleCheck(fromWaiting, attempt)
    local token = {}
    self.checkToken = token
    self.api.After(CHECK_DELAY, function()
        if self.checkToken ~= token then return end
        self:CheckAttached(fromWaiting, attempt)
    end)
end

-- Items of the loaded batch that the game refused are never planned again this
-- session. Ones still on their way in (locked in the bag) are waited for.
function Run:CheckAttached(fromWaiting, attempt)
    if not self.active or self.state ~= "loaded" or not self.batch then return end
    attempt = attempt or 1
    local attached = self.api.AttachedIDs()
    local refused, pending = {}, false
    for _, s in ipairs(self.batch.stacks) do
        if not attached[s.id] then
            local state = self.api.SlotState(s.bag, s.slot, s.id)
            if state == "refused" then
                refused[s.id] = true
            elseif state == "pending" then
                pending = true
            end
        end
    end
    if pending and attempt < MAX_CHECKS then
        self:ScheduleCheck(fromWaiting, attempt + 1)
        return
    end
    for id in pairs(refused) do self.unmailable[id] = true end
    if pending then
        -- Still not in after every check: leave this mail to the player, no reload
        -- and no auto-send.
        return
    end
    if next(attached) == nil then
        -- Nothing attached at all: move on to whatever is left.
        self:LoadNext(fromWaiting)
        return
    end
    -- Only mails after the first go out by themselves; the player always sends the first.
    if self.sentBefore and ns.settings.autoSend then self.api.Send() end
end

-- What the Stash button does.
function Run:Start()
    self.active = true
    self.state = "idle"
    self.sentBefore = false
    self.sentTo = {}
    if self.api.InCombat() then
        -- Nothing is attached in combat; the run starts when combat ends.
        self.paused = true
        self:Plan()
        notify()
        return
    end
    if self.api.AttachedCount() > 0 then
        self:ClearAndLoad()
    else
        self:LoadNext(false)
    end
end

-- Re-plans after a list edit or an untick; a loaded batch is reloaded.
function Run:Refresh()
    if self.active and self.state == "loaded" and not self.loading then
        self:ClearAndLoad()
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
    self.pendingLoad = nil
    self.paused = false
    self.active = false
    self:Plan()
    setState("idle")
end

-- Hooks: the player's own edits end the run.
function Run:OnNameChanged(userInput)
    if self.active and not self.loading and userInput then self:Cancel() end
end

function Run:OnAttachClick()
    if self.active and not self.loading then self:Cancel() end
end

function Run:OnSendMail()
    if self.active and self.state == "loaded" then setState("sending") end
end

local function settle()
    if Run.state == "waiting" then Run:LoadNext(true) end
end

function Run.events.MAIL_SEND_SUCCESS()
    if not (Run.active and Run.state == "sending") then return end
    if Run.batch then Run.sentTo[Run.batch.dest] = (Run.sentTo[Run.batch.dest] or 0) + 1 end
    setState("waiting")
    Run.api.After(SETTLE_FALLBACK, settle)
end

function Run.events.BAG_UPDATE_DELAYED() settle() end

-- Only a mail being sent can fail; anything else (a refused attachment, say) is
-- left to the attach check, so Stash never re-attaches the same refusal forever.
function Run.events.MAIL_FAILED()
    if Run.active and Run.state == "sending" then setState("failed") end
end

function Run.events.MAIL_CLOSED()
    Run:Cancel()
    Run.skipped = {}
end

function Run.events.PLAYER_REGEN_ENABLED()
    if Run.active and Run.paused then Run:LoadNext(Run.state == "waiting" or Run.sentBefore) end
end

for event, fn in pairs(Run.events) do
    ns.On(event, function(...) fn(...) end)
end

if hooksecurefunc then
    hooksecurefunc("SendMail", function() Run:OnSendMail() end)
    hooksecurefunc("ClickSendMailItemButton", function() Run:OnAttachClick() end)
    -- Right-clicking a bag item attaches it while the Send Mail tab is up.
    if C_Container then
        hooksecurefunc(C_Container, "UseContainerItem", function()
            if SendMailFrame and SendMailFrame:IsVisible() then Run:OnAttachClick() end
        end)
    end
end

ns.OnLoaded(function()
    if SendMailFrame and SendMailFrame.HookScript then
        SendMailFrame:HookScript("OnHide", function() Run:Cancel() end)
    end
    if SendMailNameEditBox and SendMailNameEditBox.HookScript then
        SendMailNameEditBox:HookScript("OnTextChanged", function(_, userInput) Run:OnNameChanged(userInput) end)
    end
end)
