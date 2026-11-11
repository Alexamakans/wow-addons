-- The preview panel docked to the right of the mailbox: what will be sent, to whom,
-- what is kept and why. Tick boxes skip an item this time; right-click edits the lists.
local _, ns = ...

local Panel = {}
ns.Panel = Panel

local ROW_HEIGHT = 20
local frame, scrollBox, status, button
local hiddenThisVisit = false -- closed with its X: stays closed until the mailbox closes
local keptOpen = false

local REASONS = {
    ["keep list"] = "keep list", ["route to self"] = "routed here", ["no destination"] = "no destination",
    ["can't be mailed"] = "can't be mailed", ["refundable"] = "refundable",
}

-- List edits ------------------------------------------------------------------

local function edited() ns.Run:Refresh() end

local function destinations()
    local out, seen = {}, {}
    local function add(n)
        if n and n ~= "" and not seen[n:lower()] and not ns.IsSelf(n) then
            seen[n:lower()] = true
            out[#out + 1] = n
        end
    end
    add(ns.settings.destination)
    for _, r in ipairs(ns.data.routes) do add(r.to) end
    for _, n in ipairs(ns.KnownCharacters()) do add(n) end
    return out
end

-- "Herb (Trade Goods)": a subclass name alone is ambiguous (Cloth armor, Cloth goods).
local function categoryLabel(classID, subClassID)
    local sub = C_Item.GetItemSubClassInfo(classID, subClassID)
    if not sub or sub == "" then return nil end
    local class = C_Item.GetItemClassInfo(classID)
    return class and class ~= "" and (sub .. " (" .. class .. ")") or sub
end

-- "Send to…" for this item, and "Send all <category> to…".
local function routeEntries(root, line, withCategory)
    local to = root:CreateButton("Send to…")
    for _, name in ipairs(destinations()) do
        to:CreateButton(name, function() ns.Lists.SetRoute({ item = line.id, to = name }); edited() end)
    end
    local first = line.stacks and line.stacks[1]
    local label = withCategory and first and first.classID and first.subClassID
        and categoryLabel(first.classID, first.subClassID)
    if label then
        local all = root:CreateButton("Send all " .. label .. " to…")
        for _, name in ipairs(destinations()) do
            all:CreateButton(name, function()
                ns.Lists.SetRoute({ class = first.classID, subclass = first.subClassID, to = name })
                edited()
            end)
        end
    end
end

local function sendLineMenu(line)
    MenuUtil.CreateContextMenu(frame, function(_, root)
        root:CreateTitle(line.name or ("item " .. line.id))
        root:CreateButton("Always keep", function() ns.Lists.AlwaysKeep(line.id); edited() end)
        routeEntries(root, line, true)
    end)
end

local function keptLineMenu(line)
    MenuUtil.CreateContextMenu(frame, function(_, root)
        root:CreateTitle(line.name or ("item " .. line.id))
        if line.reason == "keep list" then
            root:CreateButton("Always send", function() ns.Lists.AlwaysSend(line.id); edited() end)
        elseif line.reason == "route to self" then
            local rule = line.stacks and ns.Rules.Route(line.stacks[1], ns.data.routes)
            if rule and rule.item then
                root:CreateButton("Stop routing it to this character", function() ns.Lists.RemoveRoute(rule); edited() end)
            elseif rule then
                -- A category rule is shared by every character: say so, and offer this
                -- item on its own (an item rule beats a category rule).
                local label = categoryLabel(rule.class, rule.subclass) or "of this category"
                root:CreateButton("Stop routing all " .. label .. " here (all characters)",
                    function() ns.Lists.RemoveRoute(rule); edited() end)
                routeEntries(root, line, false)
            end
        elseif line.reason == "no destination" then
            root:CreateTitle("Set a default destination with the arrow next to To: first")
        elseif line.reason == "can't be mailed" then
            root:CreateTitle("The game won't attach this item")
        elseif line.reason == "refundable" then
            root:CreateTitle("Still refundable from the vendor: it can be mailed once that runs out")
        else
            -- Kept by a default category.
            root:CreateButton("Always send", function() ns.Lists.AlwaysSend(line.id); edited() end)
            routeEntries(root, line, true)
        end
    end)
end

-- Rows ------------------------------------------------------------------------

local function initRow(row, data)
    if not row.label then
        row:SetHeight(ROW_HEIGHT)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        row.check:SetSize(20, 20)
        row.check:SetPoint("LEFT", 0, 0)
        row.check:SetScript("OnClick", function(self)
            if row.data and row.data.line then ns.Run:Toggle(row.data.line.id, self:GetChecked()) end
        end)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("LEFT", row.check, "RIGHT", 2, 0)
        row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.count:SetPoint("RIGHT", -4, 0)
        row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.label:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
        row.label:SetPoint("RIGHT", row.count, "LEFT", -4, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row:SetScript("OnEnter", function(self)
            local d = self.data
            if d and d.line then
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:SetItemByID(d.line.id)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:SetScript("OnClick", function(self, button)
            local d = self.data
            if not d then return end
            if d.kind == "keptHeader" then
                keptOpen = not keptOpen
                Panel:Refresh(ns.Run.plan)
            elseif button == "RightButton" and d.kind == "send" then
                sendLineMenu(d.line)
            elseif button == "RightButton" and d.kind == "kept" then
                keptLineMenu(d.line)
            end
        end)
    end
    row.data = data
    local isLine = data.kind == "send" or data.kind == "kept"
    row.check:SetShown(data.kind == "send")
    row.check:SetChecked(data.checked)
    row.icon:SetShown(isLine)
    if isLine then row.icon:SetTexture(data.line.icon or 134400) end
    if isLine then
        row.label:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
    else
        row.label:SetPoint("LEFT", row, "LEFT", 4, 0)
    end
    local grey = data.kind == "kept" or (data.kind == "send" and not data.checked)
    row.label:SetFontObject((data.kind == "header" or data.kind == "keptHeader") and "GameFontNormal"
        or (grey and "GameFontDisableSmall" or "GameFontHighlightSmall"))
    row.label:SetText(data.text)
    row.count:SetText(data.right or "")
end

local function rows(plan)
    local out = {}
    -- Destinations in plan order; unticked lines stay under their destination.
    local byDest, order = {}, {}
    local function dest(name)
        if not byDest[name] then
            byDest[name] = {}
            order[#order + 1] = name
        end
        return byDest[name]
    end
    for _, d in ipairs(plan.dests) do
        local list = dest(d.name)
        for _, line in ipairs(d.lines) do list[#list + 1] = { line = line, checked = true } end
    end
    for _, line in ipairs(plan.skippedLines) do
        local list = dest(line.dest)
        list[#list + 1] = { line = line, checked = false }
    end
    for _, name in ipairs(order) do
        out[#out + 1] = { kind = "header", text = "To " .. name }
        local list = byDest[name]
        table.sort(list, function(a, b) return (a.line.name or "") < (b.line.name or "") end)
        for _, e in ipairs(list) do
            out[#out + 1] = { kind = "send", line = e.line, checked = e.checked, text = e.line.name, right = e.line.count }
        end
    end
    if #plan.kept > 0 then
        out[#out + 1] = { kind = "keptHeader", text = (keptOpen and "[-] " or "[+] ") .. "Kept (" .. #plan.kept .. ")" }
        if keptOpen then
            for _, line in ipairs(plan.kept) do
                out[#out + 1] = { kind = "kept", line = line, text = line.name, right = REASONS[line.reason] or line.reason }
            end
        end
    end
    return out
end

local STATUS = {
    idle = function(run)
        if not (run.active and run.paused) then return nil end
        return run.paused == "targeting" and "Waiting for the spell's targeting cursor to go away…"
            or "Waiting for combat to end…"
    end,
    loading = function() return "Loading the mail…" end,
    loaded = function(run)
        return run.batch and ("Mail %d/%d to %s is ready: press Send"):format(run.number, run.total, run.batch.dest)
    end,
    sending = function() return "Sending…" end,
    waiting = function(run)
        return run.paused and "Sent. The next mail waits for combat or the targeting cursor to end…"
            or "Sent. Loading the next mail…"
    end,
    failed = function() return "|cffff5555Sending failed: press Mail items to try again|r" end,
    stuck = function(run)
        if run.stuckReason == "locked" then
            return "|cffff5555Stopped: attachments or bag items stayed locked. Check the mail before you send it.|r"
        end
        return "|cffff5555Stopped: some items didn't attach. Check the mail before you send it.|r"
    end,
    done = function() return "All sent" end,
}

-- Frame -----------------------------------------------------------------------

-- The Mail items button, in the panel's button bar like Open Mail's Reply/Delete/Close.
local function refreshButton(plan)
    if not button then return end
    local run = ns.Run
    local blocked = ns.Plan.Blocked(ns.settings, ns.IsSelf)
    local busy = run.active and (run.state == "sending" or run.state == "waiting" or run.state == "loading")
    local failedMail = (run.state == "failed" or run.state == "stuck") and run.api.AttachedCount() > 0
    button:SetText(("Mail items (%d)"):format(plan.stackCount))
    button.reason = (run.api.IsReply() and "Not from a reply: open the Send Mail tab itself")
        or (blocked == "no destination" and "Set a default destination with the arrow next to To:")
        or (blocked == "self" and "This character is the default destination")
        or (busy and "Wait for the mail being sent")
        or ((plan.stackCount == 0 and not failedMail) and "Nothing to send")
        or nil
    button:SetEnabled(button.reason == nil)
end

local function build()
    frame = CreateFrame("Frame", "MailStashPanel", MailFrame, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_ShowButtonBar(frame)
    frame:SetSize(260, MailFrame:GetHeight())
    frame:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", 2, 0)
    frame:SetTitle("MailStash")
    if frame.CloseButton then
        frame.CloseButton:SetScript("OnClick", function()
            hiddenThisVisit = true
            frame:Hide()
        end)
    end

    button = CreateFrame("Button", "MailStashButton", frame, "UIPanelButtonTemplate")
    button:SetSize(130, 22)
    button:SetPoint("BOTTOMRIGHT", -6, 4)
    button:SetMotionScriptsWhileDisabled(true)
    button:SetScript("OnClick", function() ns.Run:Start() end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Mail items")
        GameTooltip:AddLine(self.reason or "Load the items listed here into mails, 12 stacks per mail. You press Send for each.",
            1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- The run's status: the last lines of the list area.
    status = frame.Inset:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("BOTTOMLEFT", 8, 6)
    status:SetPoint("BOTTOMRIGHT", -8, 6)
    status:SetHeight(26)
    status:SetJustifyH("LEFT")
    status:SetJustifyV("BOTTOM")

    scrollBox = CreateFrame("Frame", nil, frame.Inset, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", 4, -4)
    scrollBox:SetPoint("BOTTOMRIGHT", -20, 34)
    local scrollBar = CreateFrame("EventFrame", nil, frame.Inset, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 4, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 4, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(ROW_HEIGHT)
    view:SetElementInitializer("Button", initRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
end

function Panel:Refresh(plan)
    if not frame or not frame:IsShown() or not plan then return end
    refreshButton(plan)
    local items = 0
    for _, d in ipairs(plan.dests) do
        for _, line in ipairs(d.lines) do items = items + line.count end
    end
    frame:SetTitle(("To send — %d items, %d mail%s"):format(items, plan.mailCount, plan.mailCount == 1 and "" or "s"))
    scrollBox:SetDataProvider(CreateDataProvider(rows(plan)), ScrollBoxConstants.RetainScrollPosition)
    local fn = STATUS[ns.Run.state]
    status:SetText(fn and fn(ns.Run) or "")
end

function Panel:Show()
    if not frame then build() end
    hiddenThisVisit = false
    frame:Show()
    self:Refresh(ns.Run:CurrentPlan())
end

function Panel:IsShown()
    return frame ~= nil and frame:IsShown()
end

function Panel:Hide()
    if frame then frame:Hide() end
end

ns.Run.OnChange(function(run) Panel:Refresh(run.plan) end)
-- Bags change while no run is under way: show the fresh plan.
ns.On("BAG_UPDATE_DELAYED", function()
    if frame and frame:IsShown() and not ns.Run.active then Panel:Refresh(ns.Run:CurrentPlan()) end
end)
ns.On("MAIL_CLOSED", function()
    hiddenThisVisit = false
    Panel:Hide()
end)

-- The panel comes with the Send Mail tab, unless closed with its X this visit.
ns.OnLoaded(function()
    if not SendMailFrame then return end
    SendMailFrame:HookScript("OnShow", function()
        if ns.settings.showPanel and not hiddenThisVisit then Panel:Show() end
    end)
    SendMailFrame:HookScript("OnHide", function() Panel:Hide() end)
end)
