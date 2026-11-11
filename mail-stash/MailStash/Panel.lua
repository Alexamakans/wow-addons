-- The preview panel docked to the right of the mailbox: what will be sent, to whom,
-- what is kept and why. Tick boxes skip an item this time; right-click edits the lists.
local _, ns = ...

local Panel = {}
ns.Panel = Panel

local ROW_HEIGHT = 20
local frame, scrollBox, status
local keptOpen = false

local REASONS = {
    ["keep list"] = "keep list", ["route to self"] = "routed here", ["no destination"] = "no destination",
    ["can't be mailed"] = "can't be mailed",
}

-- List edits ------------------------------------------------------------------

local function setRoute(rule)
    local routes = ns.data.routes
    for i = #routes, 1, -1 do
        local r = routes[i]
        if (rule.item and r.item == rule.item)
            or (not rule.item and not r.item and r.class == rule.class and r.subclass == rule.subclass) then
            table.remove(routes, i)
        end
    end
    table.insert(routes, rule)
end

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

local function sendLineMenu(line)
    local first = line.stacks and line.stacks[1]
    MenuUtil.CreateContextMenu(frame, function(_, root)
        root:CreateTitle(line.name or ("item " .. line.id))
        root:CreateButton("Always keep", function()
            ns.data.keep[line.id] = true
            ns.data.send[line.id] = nil
            edited()
        end)
        local to = root:CreateButton("Send to…")
        for _, name in ipairs(destinations()) do
            to:CreateButton(name, function() setRoute({ item = line.id, to = name }); edited() end)
        end
        if first and first.classID and first.subClassID then
            local sub = C_Item.GetItemSubClassInfo(first.classID, first.subClassID)
            if sub and sub ~= "" then
                local all = root:CreateButton("Send all " .. sub .. " to…")
                for _, name in ipairs(destinations()) do
                    all:CreateButton(name, function()
                        setRoute({ class = first.classID, subclass = first.subClassID, to = name })
                        edited()
                    end)
                end
            end
        end
    end)
end

-- Removes the rule that routes this item to the current character.
local function unrouteSelf(line)
    local rule = ns.Rules.Route(line.stacks[1], ns.data.routes)
    for i, r in ipairs(ns.data.routes) do
        if r == rule then table.remove(ns.data.routes, i) return end
    end
end

local function keptLineMenu(line)
    MenuUtil.CreateContextMenu(frame, function(_, root)
        root:CreateTitle(line.name or ("item " .. line.id))
        if line.reason == "keep list" then
            root:CreateButton("Always send", function() ns.data.keep[line.id] = nil; edited() end)
        elseif line.reason == "route to self" then
            root:CreateButton("Stop routing it to this character", function() unrouteSelf(line); edited() end)
        elseif line.reason == "no destination" then
            root:CreateTitle("Set a default destination with the ▾ next to To: first")
        elseif line.reason == "can't be mailed" then
            root:CreateTitle("The game won't attach this item")
        else
            root:CreateButton("Always send", function() ns.data.send[line.id] = true; edited() end)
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
        out[#out + 1] = { kind = "header", text = "→ " .. name }
        local list = byDest[name]
        table.sort(list, function(a, b) return (a.line.name or "") < (b.line.name or "") end)
        for _, e in ipairs(list) do
            out[#out + 1] = { kind = "send", line = e.line, checked = e.checked, text = e.line.name, right = e.line.count }
        end
    end
    if #plan.kept > 0 then
        out[#out + 1] = { kind = "keptHeader", text = (keptOpen and "▾ " or "▸ ") .. "Kept (" .. #plan.kept .. ")" }
        if keptOpen then
            for _, line in ipairs(plan.kept) do
                out[#out + 1] = { kind = "kept", line = line, text = line.name, right = REASONS[line.reason] or line.reason }
            end
        end
    end
    return out
end

local STATUS = {
    idle = function(run) return run.active and run.paused and "Waiting for combat to end…" or nil end,
    loaded = function(run)
        return run.batch and ("Mail %d/%d to %s is ready: press Send"):format(run.number, run.total, run.batch.dest)
    end,
    sending = function() return "Sending…" end,
    waiting = function() return "Sent. Loading the next mail…" end,
    failed = function() return "|cffff5555Sending failed: press Mail items to try again|r" end,
    stuck = function()
        return "|cffff5555Stopped: some items didn't attach. Check the mail before you send it.|r"
    end,
    done = function() return "All sent" end,
}

-- Frame -----------------------------------------------------------------------

local function build()
    frame = CreateFrame("Frame", "MailStashPanel", MailFrame, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_HideButtonBar(frame)
    frame:SetSize(260, MailFrame:GetHeight())
    frame:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", 2, 0)
    frame:SetTitle("MailStash")
    if frame.CloseButton then frame.CloseButton:SetScript("OnClick", function() frame:Hide() end) end

    status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("BOTTOMLEFT", 12, 10)
    status:SetPoint("BOTTOMRIGHT", -12, 10)
    status:SetJustifyH("LEFT")

    scrollBox = CreateFrame("Frame", nil, frame.Inset, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", 4, -4)
    scrollBox:SetPoint("BOTTOMRIGHT", -20, 4)
    local scrollBar = CreateFrame("EventFrame", nil, frame.Inset, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 4, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 4, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(ROW_HEIGHT)
    view:SetElementInitializer("Button", initRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
    frame.Inset:SetPoint("BOTTOMRIGHT", -6, 28)
end

function Panel:Refresh(plan)
    if not frame or not frame:IsShown() or not plan then return end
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
    frame:Show()
    self:Refresh(ns.Run.plan or ns.Run:Plan())
end

function Panel:Hide()
    if frame then frame:Hide() end
end

ns.Run.OnChange(function(run) Panel:Refresh(run.plan) end)
ns.On("MAIL_CLOSED", function() Panel:Hide() end)
