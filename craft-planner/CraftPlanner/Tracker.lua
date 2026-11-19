-- Tracker: the pinned craft queue tracker. Our own frame (a module inside
-- ObjectiveTrackerFrame would taint it), anchored under the tracker's last shown module and styled
-- like its modules. It lists this character's queue entries and what they still need.
-- It only reads State; State.OnChange listeners redraw and never call ns.Refresh.
local _, ns = ...

local Tracker = {}
ns.Tracker = Tracker

local WIDTH_DEFAULT, HEADER_H, LINE_GAP, INDENT = 260, 26, 2, 12
local DEFAULT_POINT = { "TOPRIGHT", UIParent, "TOPRIGHT", -60, -230 }

local frame, header, rows = nil, nil, {}
local collapsed = false

local function font(name, fallback) return _G[name] and name or fallback end
local function color(name, r, g, b)
    local c = OBJECTIVE_TRACKER_COLOR and OBJECTIVE_TRACKER_COLOR[name]
    if c then return c.r, c.g, c.b end
    return r, g, b
end

-- An item's name, or "item:<id>" until it loads (the tracker is redrawn then).
local function itemName(itemID)
    return ns.ItemName(itemID, Tracker.Redraw) or ("item:" .. itemID)
end

-- Whether an item can't be mailed: it binds when picked up, or is a quest item
-- (Enum.ItemBind OnAcquire = 1, Quest = 4). nil until the item's data has loaded; the
-- tracker is redrawn then.
local function soulbound(itemID)
    ns.ItemName(itemID, Tracker.Redraw)
    local bindType = select(14, C_Item.GetItemInfo(itemID))
    if bindType == nil then return nil end
    return bindType == 1 or bindType == 4
end

local function recipeName(recipeID)
    local info = C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo and C_TradeSkillUI.GetRecipeInfo(recipeID)
    return info and info.name
end

local function who(guid)
    return ns.State.NameOf(guid) or "?"
end

-- " (+x on alts)": what other usable characters hold (bags, bank, mail), or "".
local function onAlts(itemID, me)
    if not (GlobalInventoryAPI and GlobalInventoryAPI.Holdings) then return "" end
    local n = 0
    for _, h in ipairs(GlobalInventoryAPI.Holdings(itemID) or {}) do
        if h.guid ~= me and ns.queue:IsUsable(h.guid) then n = n + (h.bags or 0) + (h.bank or 0) + (h.mail or 0) end
    end
    return n > 0 and (" |cff7fd47f(+" .. n .. " on alts)|r") or ""
end

-- Amount popup and menu --------------------------------------------------------------------

local function editBoxOf(dialog)
    return dialog.GetEditBox and dialog:GetEditBox() or dialog.editBox
end

local function amountOf(dialog)
    local box = editBoxOf(dialog)
    return math.floor(tonumber(box:GetText()) or 0)
end

local function setAmount(dialog, recipeID)
    local n = amountOf(dialog)
    if n > 0 and ns.queue then
        ns.queue:Set(UnitGUID("player"), recipeID, math.min(n, 9999))
        ns.Refresh()
    end
end

local function registerPopup()
    StaticPopupDialogs["CRAFTPLANNER_AMOUNT"] = {
        text = "Crafts to queue for %s:",
        button1 = ACCEPT,
        button2 = CANCEL,
        hasEditBox = 1,
        maxLetters = 4,
        OnShow = function(dialog, data)
            local box = editBoxOf(dialog)
            box:SetNumeric(true)
            box:SetText(tostring(data.remaining))
            box:HighlightText()
        end,
        OnAccept = function(dialog, data) setAmount(dialog, data.recipeID) end,
        EditBoxOnEnterPressed = function(box)
            local dialog = box:GetParent()
            setAmount(dialog, dialog.data.recipeID)
            dialog:Hide()
        end,
        EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
end

local function openMenu(owner, row)
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(row.name)
        root:CreateButton("Change amount...", function()
            StaticPopup_Show("CRAFTPLANNER_AMOUNT", row.name, nil,
                { recipeID = row.recipeID, remaining = row.remaining })
        end)
        root:CreateButton("Remove", function()
            ns.queue:Remove(UnitGUID("player"), row.recipeID)
            ns.Refresh()
        end)
    end)
end

local function openRecipe(row)
    local info = C_TradeSkillUI.GetRecipeInfo and C_TradeSkillUI.GetRecipeInfo(row.recipeID)
    if info and info.learned and C_TradeSkillUI.OpenRecipe then
        C_TradeSkillUI.OpenRecipe(row.recipeID)
    end
end

-- Rows ---------------------------------------------------------------------------------------

local function getRow(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, frame)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.text = r:CreateFontString(nil, "ARTWORK")
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(true)
    r.text:SetPoint("TOPLEFT")
    r:SetScript("OnClick", function(self, button)
        local spec = self.spec
        if not (spec and spec.recipeID) then return end
        if button == "RightButton" then openMenu(self, spec) else openRecipe(spec) end
    end)
    rows[i] = r
    return r
end

-- Builds the list of { text, kind = "block"|"group"|"line", ... } for this character.
local function build()
    local mine = ns.State.Mine()
    local me = UnitGUID("player")
    local list = {}
    local function add(spec) list[#list + 1] = spec end
    local function group(title, items, line)
        if #items == 0 then return end
        add({ kind = "group", text = title })
        for _, v in ipairs(items) do add(line(v)) end
    end

    for _, e in ipairs(mine.entries) do
        local name = (e.output and ns.ItemName(e.output, Tracker.Redraw)) or recipeName(e.recipeID) or ("recipe:" .. e.recipeID)
        add({ kind = "block", text = name .. " ×" .. e.remaining, recipeID = e.recipeID,
              name = name, remaining = e.remaining })
    end

    local own, others = {}, {}
    for _, c in ipairs(mine.crafts) do
        if c.forGuid == me or c.forGuid == nil then own[#own + 1] = c else others[#others + 1] = c end
    end
    group("To craft", own, function(c)
        local it = mine.items[c.itemID] or {}
        local have, need = it.have or 0, it.need or 0
        return { kind = "line", text = itemName(c.itemID) .. " " .. have .. "/" .. need .. onAlts(c.itemID, me),
                 done = have >= need }
    end)
    group("To collect", mine.collect, function(c)
        return { kind = "line", text = itemName(c.itemID) .. " ×" .. c.count .. " (" .. (c.where == "bank" and "bank" or "mailbox") .. ")" }
    end)
    group("Requested", mine.requests, function(r)
        return { kind = "line", text = itemName(r.itemID) .. " ×" .. r.count .. " from " .. who(r.from) .. (r.crafted and " (crafts)" or "") }
    end)
    -- Other characters' buys come after this one's: buying here and mailing works too.
    local buys = {}
    for _, b in ipairs(mine.buys) do buys[#buys + 1] = b end
    local result = ns.State.Result()
    if result then
        for _, b in ipairs(ns.Needs.OthersBuys(result, me, soulbound)) do buys[#buys + 1] = b end
    end
    group("To buy", buys, function(b)
        if b.forGuid then
            return { kind = "line", text = itemName(b.itemID) .. " ×" .. b.count .. " for " .. who(b.forGuid) }
        end
        local it = mine.items[b.itemID] or {}
        local need = it.need or b.count
        local have = math.max(0, need - b.count)
        return { kind = "line", text = itemName(b.itemID) .. " " .. have .. "/" .. need, done = have >= need }
    end)

    local sends = {}
    for _, s in ipairs(mine.sends) do sends[#sends + 1] = s end
    table.sort(sends, function(a, b)
        local x, y = who(a.to), who(b.to)
        if x ~= y then return x < y end
        return a.itemID < b.itemID
    end)
    group("To send", sends, function(s)
        local where = {}
        if (s.bank or 0) > 0 then where[#where + 1] = "bank" end
        if (s.mail or 0) > 0 then where[#where + 1] = "mailbox" end
        local suffix = #where > 0 and (" (" .. table.concat(where, ", ") .. ")") or ""
        return { kind = "line", text = itemName(s.itemID) .. " ×" .. s.count .. " to " .. who(s.to) .. suffix }
    end)
    group("To craft for others", others, function(c)
        return { kind = "line", text = itemName(c.itemID) .. " ×" .. c.crafts .. " for " .. who(c.forGuid) }
    end)
    return list
end

-- Frame --------------------------------------------------------------------------------------

local function setCollapseArt(button)
    local kind = collapsed and "expand" or "collapse"
    local base = "ui-questtrackerbutton-secondary-" .. kind
    button:SetNormalAtlas(base)
    button:SetPushedAtlas(base .. "-pressed")
end

local function create()
    frame = CreateFrame("Frame", "CraftPlannerTracker", UIParent)
    frame:SetFrameStrata("LOW")
    frame:SetClampedToScreen(true)

    local ok, h = pcall(CreateFrame, "Frame", nil, frame, "ObjectiveTrackerModuleHeaderTemplate")
    if ok and h and h.Text and h.MinimizeButton then
        header = h
    else
        header = CreateFrame("Frame", nil, frame)
        header:SetSize(WIDTH_DEFAULT, HEADER_H)
        header.Text = header:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        header.Text:SetPoint("LEFT", 7, 0)
        local b = CreateFrame("Button", nil, header)
        b:SetSize(16, 16)
        b:SetPoint("RIGHT", 1, 0)
        b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        header.MinimizeButton = b
    end
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header.Text:SetText("Craft Queue")
    header.MinimizeButton:SetScript("OnClick", function()
        collapsed = not collapsed
        Tracker.Redraw()
    end)
    registerPopup()
end

-- The lowest module the objective tracker is showing. ObjectiveTrackerFrame itself keeps
-- its Edit Mode height, so its bottom edge can sit far below (or above) the last quest.
local function lastModule(ot)
    local last
    for _, m in ipairs(ot.modules or {}) do
        if m:IsShown() and (m.GetContentsHeight and m:GetContentsHeight() or 0) > 0 then last = m end
    end
    return last
end

local function anchor(width)
    frame:ClearAllPoints()
    frame:SetWidth(width)
    local ot = ObjectiveTrackerFrame
    if not (ot and ot:IsShown()) then
        frame:SetPoint(unpack(DEFAULT_POINT))
        return
    end
    local m = lastModule(ot)
    if m then
        frame:SetPoint("TOPLEFT", m, "BOTTOMLEFT", 0, -(ot.moduleSpacing or 10))
    elseif ot.Header and ot.Header:IsShown() then
        -- Collapsed or empty: right under "All Objectives".
        frame:SetPoint("TOPLEFT", ot.Header, "BOTTOMLEFT", 0, -10)
    else
        frame:SetPoint("TOPLEFT", ot, "TOPLEFT", 0, -38)
    end
end

-- Re-anchors (without a full redraw) whenever the objective tracker lays itself out again.
-- Its dirty updates call a closure over the original Update, so hook what every layout
-- touches instead: it re-points its background to the last module, or hides it.
local function hookObjectiveTracker()
    local ot = ObjectiveTrackerFrame
    if not ot or Tracker.hooked then return end
    Tracker.hooked = true
    local function reanchor()
        if frame and frame:IsShown() then anchor(frame:GetWidth()) end
    end
    if ot.NineSlice then
        hooksecurefunc(ot.NineSlice, "SetPoint", reanchor)
        ot.NineSlice:HookScript("OnHide", reanchor)
    end
    ot:HookScript("OnShow", reanchor)
    ot:HookScript("OnHide", reanchor)
end

function Tracker.Redraw()
    if not ns.settings then return end
    if not ns.settings.tracker or not ns.State then
        if frame then frame:Hide() end
        return
    end
    local list = build()
    if #list == 0 then
        if frame then frame:Hide() end
        return
    end
    if not frame then create() end

    local width = (ObjectiveTrackerFrame and ObjectiveTrackerFrame:GetWidth() or 0)
    if width < 100 then width = WIDTH_DEFAULT end
    anchor(width)
    header:SetWidth(width)
    setCollapseArt(header.MinimizeButton)

    local y = HEADER_H + LINE_GAP
    local used = 0
    for i, spec in ipairs(list) do
        local r = getRow(i)
        if collapsed then
            r:Hide()
        else
            used = i
            r.spec = spec
            local indent = spec.kind == "line" and INDENT or 0
            r.text:SetFontObject(spec.kind == "block" and font("ObjectiveTrackerHeaderFont", "GameFontNormal")
                or font("ObjectiveFont", "GameFontHighlightSmall"))
            if spec.kind == "line" then
                local cr, cg, cb
                if spec.done then cr, cg, cb = color("Complete", 0.6, 0.6, 0.6) else cr, cg, cb = 1, 1, 1 end
                r.text:SetTextColor(cr, cg, cb)
            else
                r.text:SetTextColor(1, 0.82, 0)
            end
            r.text:SetWidth(width - indent - 4)
            r.text:SetText(spec.text)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", frame, "TOPLEFT", indent, -y)
            local h = math.max(r.text:GetStringHeight(), 12)
            r:SetSize(width - indent, h)
            r:EnableMouse(spec.recipeID ~= nil)
            r:Show()
            y = y + h + LINE_GAP
        end
    end
    for i = used + 1, #rows do rows[i]:Hide() end
    frame:SetHeight(y + 4)
    frame:Show()
end

ns.OnRefresh(Tracker.Redraw)

ns.OnLoaded(function()
    hookObjectiveTracker()
    ns.State.OnChange(Tracker.Redraw)
    Tracker.Redraw()
end)
