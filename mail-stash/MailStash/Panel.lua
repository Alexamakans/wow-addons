-- The preview panel docked to the right of the mailbox: what will be sent, to whom,
-- what is kept and why. Tick boxes skip an item this time; right-click edits the lists.
local _, ns = ...

local Panel = {}
ns.Panel = Panel

local ROW_HEIGHT = 20
local frame, scrollBox, status, button, requestedButton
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
                Panel:Refresh()
            elseif button == "RightButton" and d.kind == "send" then
                sendLineMenu(d.line)
            elseif button == "RightButton" and d.kind == "kept" then
                keptLineMenu(d.line)
            end
        end)
    end
    row.data = data
    local isLine = data.kind == "send" or data.kind == "kept" or data.kind == "requested" or data.kind == "short"
    row.check:SetShown(data.kind == "send")
    row.check:SetChecked(data.checked)
    row.icon:SetShown(isLine)
    if isLine then row.icon:SetTexture(data.line.icon or 134400) end
    if isLine then
        row.label:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
    else
        row.label:SetPoint("LEFT", row, "LEFT", 4, 0)
    end
    local grey = data.kind == "kept" or data.kind == "short" or (data.kind == "send" and not data.checked)
    row.label:SetFontObject((data.kind == "header" or data.kind == "keptHeader") and "GameFontNormal"
        or (data.kind == "recipient" and "GameFontNormalSmall")
        or (grey and "GameFontDisableSmall" or "GameFontHighlightSmall"))
    row.label:SetText(data.text)
    row.count:SetText(data.right or "")
end

-- Item names that weren't loaded at the last draw: the panel redraws when one arrives.
local waitingNames = {}

local function itemName(id)
    local name = C_Item.GetItemNameByID(id)
    if name then return name end
    waitingNames[id] = true
    if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    return "item " .. id
end

-- The Requested section: what the craft queue asked this character to send, by
-- recipient. What can't go from the bags is greyed: the bank part needs withdrawing.
local function requestedRows(out, sends, req)
    if #sends == 0 then return end
    local missing = {}
    for _, m in ipairs(req.missing) do
        local key = m.itemID .. ":" .. m.toName:lower()
        missing[key] = (missing[key] or 0) + m.count
    end
    local list = {}
    for _, r in ipairs(sends) do
        if (r.count or 0) > 0 and r.toName then list[#list + 1] = r end
    end
    if #list == 0 then return end
    local names = {}
    for _, r in ipairs(list) do names[r.itemID] = names[r.itemID] or itemName(r.itemID) end
    table.sort(list, function(a, b)
        if a.toName:lower() ~= b.toName:lower() then return a.toName:lower() < b.toName:lower() end
        return names[a.itemID] < names[b.itemID]
    end)
    out[#out + 1] = { kind = "header", text = "Requested" }
    local current
    for _, r in ipairs(list) do
        if not ns.SameName(current, r.toName) then
            current = r.toName
            out[#out + 1] = { kind = "recipient", text = r.toName }
        end
        local line = { id = r.itemID, icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(r.itemID) }
        local key = r.itemID .. ":" .. r.toName:lower()
        local short = math.min(missing[key] or 0, r.count)
        missing[key] = (missing[key] or 0) - short
        local inBank = math.min(short, r.bank or 0)
        local ready, name = r.count - short, names[r.itemID]
        if ready > 0 then
            out[#out + 1] = { kind = "requested", line = line, text = name, right = "×" .. ready }
        end
        if inBank > 0 then
            out[#out + 1] = { kind = "short", line = line, text = name, right = "×" .. inBank .. " in bank — withdraw first" }
        end
        if short - inBank > 0 then
            out[#out + 1] = { kind = "short", line = line, text = name, right = "×" .. (short - inBank) .. " not in bags" }
        end
    end
end

local function rows(plan, sends, req)
    local out = {}
    requestedRows(out, sends, req)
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
    splitting = function() return "Splitting a stack…" end,
    loaded = function(run)
        return run.batch and ("Mail %d/%d to %s is ready: press Send"):format(run.number, run.total, run.batch.dest)
    end,
    sending = function() return "Sending…" end,
    waiting = function(run)
        return run.paused and "Sent. The next mail waits for combat or the targeting cursor to end…"
            or "Sent. Loading the next mail…"
    end,
    failed = function(run)
        return ("|cffff5555Sending failed: press %s to try again|r"):format(
            run.mode == "requested" and "Send requested" or "Mail items")
    end,
    stuck = function(run)
        if run.stuckReason and run.stuckReason ~= "locked" then
            return "|cffff5555Stopped: " .. run.stuckReason .. ".|r"
        end
        if run.stuckReason == "locked" then
            return "|cffff5555Stopped: attachments or bag items stayed locked. Check the mail before you send it.|r"
        end
        return "|cffff5555Stopped: some items didn't attach. Check the mail before you send it.|r"
    end,
    done = function() return "All sent" end,
}

-- Frame -----------------------------------------------------------------------

-- The Mail items and Send requested buttons, in the panel's button bar like Open
-- Mail's Reply/Delete/Close.
local function refreshButtons(plan, req)
    if not button then return end
    local run = ns.Run
    local blocked = ns.Plan.Blocked(ns.settings, ns.IsSelf)
    local busy = run.active and (run.state == "sending" or run.state == "waiting" or run.state == "loading"
        or run.state == "splitting")
    local failedMail = (run.state == "failed" or run.state == "stuck") and run.api.AttachedCount() > 0
    local reply = run.api.IsReply() and "Not from a reply: open the Send Mail tab itself"
    button:SetText(("Mail items (%d)"):format(plan.stackCount))
    button.reason = reply
        or (blocked == "no destination" and "Set a default destination with the arrow next to To:")
        or (blocked == "self" and "This character is the default destination")
        or (busy and "Wait for the mail being sent")
        or ((plan.stackCount == 0 and not failedMail) and "Nothing to send")
        or nil
    button:SetEnabled(button.reason == nil)

    requestedButton:SetShown(CraftPlannerAPI ~= nil)
    local mails = req.mailCount
    requestedButton:SetText(("Send requested (%d mail%s)"):format(mails, mails == 1 and "" or "s"))
    requestedButton.reason = reply
        or (not run.api.CanAttach() and "Open the Send Mail tab")
        or (busy and "Wait for the mail being sent")
        or ((mails == 0 and not (failedMail and run.mode == "requested")) and "Nothing requested is in the bags")
        or nil
    requestedButton:SetEnabled(requestedButton.reason == nil)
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
    button:SetSize(104, 22)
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

    requestedButton = CreateFrame("Button", "MailStashRequestedButton", frame, "UIPanelButtonTemplate")
    requestedButton:SetSize(142, 22)
    requestedButton:SetPoint("RIGHT", button, "LEFT", -2, 0)
    requestedButton:SetMotionScriptsWhileDisabled(true)
    requestedButton:SetScript("OnClick", function() ns.Run:StartRequested() end)
    requestedButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Send requested")
        GameTooltip:AddLine(self.reason or "Mail exactly what your other characters' craft queues asked this one for, "
            .. "splitting stacks where needed. You press Send for each.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    requestedButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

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

function Panel:Refresh()
    if not frame or not frame:IsShown() then return end
    local plan = ns.Run:CurrentPlan()
    local req = ns.Run:CurrentPlan("requested")
    waitingNames = {}
    refreshButtons(plan, req)
    local items = 0
    for _, d in ipairs(plan.dests) do
        for _, line in ipairs(d.lines) do items = items + line.count end
    end
    frame:SetTitle(("To send — %d items, %d mail%s"):format(items, plan.mailCount, plan.mailCount == 1 and "" or "s"))
    scrollBox:SetDataProvider(CreateDataProvider(rows(plan, ns.Run:Sends(), req)), ScrollBoxConstants.RetainScrollPosition)
    local fn = STATUS[ns.Run.state]
    status:SetText(fn and fn(ns.Run) or "")
end

function Panel:Show()
    if not frame then build() end
    hiddenThisVisit = false
    frame:Show()
    self:Refresh()
end

function Panel:IsShown()
    return frame ~= nil and frame:IsShown()
end

function Panel:Hide()
    if frame then frame:Hide() end
end

ns.Run.OnChange(function() Panel:Refresh() end)
-- Bags change while no run is under way: show the fresh plan.
ns.On("BAG_UPDATE_DELAYED", function()
    if frame and frame:IsShown() and not ns.Run.active then Panel:Refresh() end
end)
-- A name the Requested section was waiting for has loaded.
ns.On("ITEM_DATA_LOAD_RESULT", function(itemID)
    if waitingNames[itemID] and frame and frame:IsShown() then Panel:Refresh() end
end)
-- The craft queue changed: redraw the Requested section (the run's own re-plan is in Run.lua).
ns.OnLoaded(function()
    if CraftPlannerAPI and CraftPlannerAPI.OnChange then
        CraftPlannerAPI.OnChange(function()
            if frame and frame:IsShown() then Panel:Refresh() end
        end)
    end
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
