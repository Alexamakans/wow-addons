-- The Send Mail tab: a destination picker (the arrow next to "To:") and the default
-- destination filled in when the tab opens. The Mail items button is in the panel.
local _, ns = ...

local picker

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
                -- Picking a recipient by hand ends a run, like typing one does.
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
        -- Only a full name ("First Last") is a character; a first name alone is completed
        -- from the characters seen with MailStash when exactly one has it.
        local text = strtrim(SendMailNameEditBox:GetText() or "")
        local full = ns.ResolveName(text)
        local label = (text == "" and "Type a name to make it the default")
            or (not full and ("Type the full name to make it the default"))
            or ("Make \"" .. full .. "\" the default")
        local set = root:CreateButton(label, function() setDefault(full) end)
        if not full or ns.IsSelf(full) or ns.SameName(full, ns.settings.destination) then set:SetEnabled(false) end
        if not ns.Panel:IsShown() then
            root:CreateButton("Show the MailStash panel", function() ns.Panel:Show() end)
        end
    end)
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
end

local function autofill()
    if not ns.settings.autofill or ns.Run.active then return end
    local d = ns.settings.destination
    if d ~= "" and not ns.IsSelf(d) and (SendMailNameEditBox:GetText() or "") == "" then
        SendMailNameEditBox:SetText(d)
    end
end

-- Clicking into To: while it holds the default destination selects the name, so typing
-- replaces it and the game's name autocomplete sees only what was typed.
local function selectDefault(box)
    if ns.SameName(strtrim(box:GetText() or ""), ns.settings.destination) then box:HighlightText() end
end

ns.OnLoaded(function()
    if not SendMailFrame then return end
    build()
    SendMailFrame:HookScript("OnShow", autofill)
    SendMailNameEditBox:HookScript("OnEditFocusGained", selectDefault)
end)
