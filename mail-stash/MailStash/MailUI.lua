-- The Send Mail tab: a ▾ destination picker next to "To:", the Stash button, and the
-- default destination filled in when the tab opens.
local _, ns = ...

local picker, stash

local function setDefault(name)
    ns.settings.destination = name
    ns.Run:Refresh()
end

local function openPicker()
    MenuUtil.CreateContextMenu(picker, function(_, root)
        local listed = {}
        local function entry(name, suffix)
            if not name or name == "" or listed[name:lower()] or ns.IsSelf(name) then return end
            listed[name:lower()] = true
            root:CreateButton(name .. (suffix or ""), function()
                -- Picking a recipient by hand ends a stash run, like typing one does.
                if ns.Run.active then ns.Run:Cancel() end
                SendMailNameEditBox:SetText(name)
                SendMailNameEditBox:SetCursorPosition(0)
            end)
        end
        root:CreateTitle("Send to")
        entry(ns.settings.destination, " (default)")
        for _, r in ipairs(ns.data.routes) do entry(r.to) end
        local others = ns.KnownCharacters()
        if #others > 0 then root:CreateDivider() end
        for _, name in ipairs(others) do entry(name) end
        root:CreateDivider()
        local text = strtrim(SendMailNameEditBox:GetText() or "")
        local set = root:CreateButton(text ~= "" and ("Make \"" .. text .. "\" the default") or "Type a name to make it the default",
            function() setDefault(text) end)
        if text == "" or ns.IsSelf(text) or text == ns.settings.destination then set:SetEnabled(false) end
    end)
end

local function refreshStash()
    if not stash or not SendMailFrame:IsShown() then return end
    local plan = ns.Run:CurrentPlan()
    local blocked = ns.Plan.Blocked(ns.settings, ns.IsSelf)
    stash:SetText(("Mail items (%d)"):format(plan.stackCount))
    stash.reason = (blocked == "no destination" and "Set a default destination with the ▾ next to To:")
        or (blocked == "self" and "This character is the default destination")
        or (plan.stackCount == 0 and "Nothing to send")
        or nil
    stash:SetEnabled(stash.reason == nil)
end

local function build()
    picker = CreateFrame("Button", nil, SendMailFrame)
    picker:SetSize(24, 24)
    picker:SetPoint("LEFT", SendMailNameEditBox, "RIGHT", 2, 0)
    picker:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    picker:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down")
    picker:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    picker:SetScript("OnClick", openPicker)
    picker:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Pick a recipient")
        GameTooltip:Show()
    end)
    picker:SetScript("OnLeave", function() GameTooltip:Hide() end)

    stash = CreateFrame("Button", "MailStashButton", SendMailFrame, "UIPanelButtonTemplate")
    -- At the end of the Subject row: the bottom of the tab is full (money, C.O.D., Send).
    -- The Subject box is 220 wide; it gives up the button's width plus a gap.
    stash:SetSize(108, 22)
    SendMailSubjectEditBox:SetWidth(220 - 108 - 6)
    stash:SetPoint("LEFT", SendMailSubjectEditBox, "RIGHT", 6, 0)
    stash:SetMotionScriptsWhileDisabled(true)
    stash:SetScript("OnClick", function()
        ns.Run:Start()
        ns.Panel:Show()
    end)
    stash:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Mail items")
        GameTooltip:AddLine(self.reason or "Load everything this character isn't using into mails to your bank alt, 12 stacks per mail. You press Send for each.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    stash:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function autofill()
    if not ns.settings.autofill or ns.Run.active then return end
    local d = ns.settings.destination
    if d ~= "" and not ns.IsSelf(d) and (SendMailNameEditBox:GetText() or "") == "" then
        SendMailNameEditBox:SetText(d)
    end
end

ns.OnLoaded(function()
    if not SendMailFrame then return end
    build()
    SendMailFrame:HookScript("OnShow", function()
        autofill()
        refreshStash()
    end)
end)

ns.On("MAIL_SHOW", refreshStash)
ns.On("BAG_UPDATE_DELAYED", refreshStash)
ns.Run.OnChange(refreshStash)
