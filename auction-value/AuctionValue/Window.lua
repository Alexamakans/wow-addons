-- The search window (/av): every item with auction data for this realm and faction (or,
-- with the Neutral AH box ticked, the realm's neutral auction house), best fuzzy match first, with its current low and median and its 7-day median. Rows come from
-- Search.Rows; this file only draws them. Laid out like GlobalInventory's window.
-- A picker at the top switches between that Prices view and the shopping lists (ns.lists):
-- a list view shows its lines (Want, Have, Cost), and typing in the search box shows the
-- items that match instead, click one to add it.
local _, ns = ...
local Window = {}
ns.Window = Window

local WIDTH, VISIBLE_ROWS = 520, 15
local ROW_HEIGHT, ICON_SIZE, HEADER_HEIGHT = 22, 18, 16
local HEIGHT = 82 + HEADER_HEIGHT + VISIBLE_ROWS * ROW_HEIGHT + 8
local COL_W = 92 -- each price column, right-aligned
local GREY = "|cff808080"
local PRICE_HEADS = { "Low", "Median", "7-day median" }
local LIST_HEADS = { "Want", "Have", "Cost" }
local NCOLS = 3
local PICKER_W = 140

local frame, scrollBox, searchBox, neutralToggle, showToggle, picker, headers
local renameButton, deleteButton, totalText
local view = nil -- the list shown, by name; nil for the Prices view (not saved)
local pending = false
local focusedBox = nil -- the Want box being typed in; redraws wait for it
local deferred = false -- a redraw was skipped while it had focus
-- A name that wasn't loaded has arrived: redraw (only while the window is shown).
local function namesLoaded() Window:QueueRefresh() end

-- "item:<id>:0:0:0:0:0:<suffix>" for a "<id>:<suffix>" key; the plain ID otherwise.
local function itemString(key)
    local id, suffix = key:match("^(%d+):(%-?%d+)$")
    if id then return ("item:%s:0:0:0:0:0:%s"):format(id, suffix) end
    return "item:" .. key
end

-- The saved name, else the client's (an item scanned before names were saved). A plain
-- item's name is saved once known; a suffix item's base name only finds it, so it isn't.
-- An item the client hasn't loaded is asked for, and the window redrawn when it arrives.
local function nameOf(key)
    local saved = ns.db:Name(key)
    if saved then return saved end
    local id = tonumber(key:match("^(%d+)"))
    local name = id and ns.ItemName(id, namesLoaded)
    if name and not key:find(":") then ns.db:SetName(key, name) end
    return name
end

local function showItemTooltip(row)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(itemString(row.data.key))
    if row.data.none then
        GameTooltip:AddLine("The latest full scan didn't list it.", 0.6, 0.6, 0.6, true)
    end
    GameTooltip:Show()
end

local function changed()
    ns.API.ShoppingChanged()
    Window:QueueRefresh()
end

-- Ask for a list name; onName(list) runs with the new list. A refused name is told briefly.
local function newListPrompt(onName)
    ns.Prompt({
        text = "Name of the new shopping list:",
        maxLetters = 40,
        onAccept = function(text)
            local list, why = ns.lists:Create(strtrim(text or ""))
            if not list then
                ns.Print("Can't make that list: " .. tostring(why) .. ".")
                return
            end
            onName(list)
            changed()
        end,
    })
end

local function showView(name)
    if focusedBox then focusedBox:ClearFocus() end -- commits to its own list first
    view = name
    if searchBox then searchBox:SetText("") end
    if picker then picker:GenerateMenu() end
    Window:Refresh()
end

-- Right-click on a Prices row: add the item to a list.
local function priceMenu(row)
    local key, name = row.data.key, row.data.name
    MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateTitle(name)
        for _, list in ipairs(ns.lists:All()) do
            local listName = list.name
            root:CreateButton("Add to " .. listName, function()
                ns.lists:Add(listName, key, 1)
                changed()
            end)
        end
        root:CreateButton("Add to new list…", function()
            newListPrompt(function(list) ns.lists:Add(list.name, key, 1) end)
        end)
    end)
end

local function lineMenu(row)
    local key, listName = row.data.key, row.data.list
    MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateTitle(row.data.name)
        root:CreateButton("Remove", function()
            if listName then ns.lists:Remove(listName, key) end
            changed()
        end)
    end)
end

local function onRowClick(row, button)
    local data = row.data
    if button == "RightButton" then
        if data.kind == "line" then lineMenu(row)
        elseif data.kind == "price" then priceMenu(row) end
        return
    end
    if data.kind == "hit" then
        ns.lists:Add(view, data.key, 1)
        searchBox:SetText("")
        changed()
        return
    end
    local _, link = C_Item.GetItemInfo(itemString(data.key))
    if link then HandleModifiedItemClick(link) end
end

-- Commit what was typed in a line's Want box: a number of 1 or more, else put the old one back.
local function commitWant(box)
    local row = box:GetParent()
    local data = row.data
    if not (data and data.kind == "line" and data.list) then return end
    local n = tonumber(box:GetText())
    if n and n >= 1 and math.floor(n) ~= data.want then
        ns.lists:SetWant(data.list, data.key, n)
        changed()
    else
        box:SetText(tostring(data.want))
    end
end

local function buildRow(row)
    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetSize(ICON_SIZE, ICON_SIZE)
    row.Icon:SetPoint("LEFT", 4, 0)

    row.cols = {}
    for i = NCOLS, 1, -1 do
        local t = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        t:SetSize(COL_W, ROW_HEIGHT)
        t:SetJustifyH("RIGHT")
        t:SetWordWrap(false)
        if i == NCOLS then
            t:SetPoint("RIGHT", -6, 0)
        else
            t:SetPoint("RIGHT", row.cols[i + 1], "LEFT", 0, 0)
        end
        row.cols[i] = t
    end

    row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)
    row.Name:SetPoint("LEFT", row.Icon, "RIGHT", 6, 0)
    row.Name:SetPoint("RIGHT", row.cols[1], "LEFT", -6, 0)

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)

    row:SetScript("OnEnter", showItemTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", onRowClick)

    local box = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    box:SetSize(56, 18)
    box:SetPoint("RIGHT", row.cols[1], "RIGHT", -6, 0)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(5)
    box:SetJustifyH("CENTER")
    box:SetScript("OnEnterPressed", box.ClearFocus)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEditFocusGained", function(self) focusedBox = self end)
    box:SetScript("OnEditFocusLost", function(self)
        commitWant(self)
        if focusedBox == self then focusedBox = nil end
        -- A redraw that came while typing runs now, after the commit.
        if deferred then
            deferred = false
            Window:QueueRefresh()
        end
    end)
    row.WantBox = box
end

local function initRow(row, data)
    if not row.Icon then buildRow(row) end
    -- Rows are reused: a focused Want box commits to the line it was for before it changes.
    if row.WantBox:HasFocus() and not (row.data and row.data.key == data.key and row.data.kind == data.kind
            and row.data.list == data.list) then
        row.WantBox:ClearFocus()
    end
    row.data = data
    row.Icon:SetTexture(data.itemID and C_Item.GetItemIconByID(data.itemID) or 134400)
    local quality = data.itemID and C_Item.GetItemQualityByID(data.itemID)
    local color = quality and ITEM_QUALITY_COLORS[quality]
    if color and not data.unnamed then
        row.Name:SetTextColor(color.r, color.g, color.b)
    else
        row.Name:SetTextColor(0.6, 0.6, 0.6)
    end
    row.Name:SetText(data.name)
    local isLine = data.kind == "line"
    row.WantBox:SetShown(isLine)
    if isLine then
        if not row.WantBox:HasFocus() then row.WantBox:SetText(tostring(data.want)) end
        row.cols[1]:SetText("")
        row.cols[2]:SetText(tostring(data.have))
        row.cols[3]:SetText(data.missing > 0 and ns.MoneyText(data.cost) or (GREY .. "done|r"))
        return
    elseif data.kind == "hit" then
        row.cols[1]:SetText("")
        row.cols[2]:SetText("")
        row.cols[3]:SetText(GREY .. "click to add|r")
        return
    end
    if data.none then
        row.cols[1]:SetText(GREY .. "none listed|r")
        row.cols[2]:SetText("")
    else
        row.cols[1]:SetText(ns.MoneyText(data.low))
        row.cols[2]:SetText(ns.MoneyText(data.med))
    end
    row.cols[3]:SetText(ns.MoneyText(data.week))
end

local function create()
    frame = ns.NewWindow({ name = "AuctionValueFrame", width = WIDTH, height = HEIGHT, save = "window" })
    -- Typing goes straight into the search box.
    frame:SetScript("OnShow", function()
        searchBox:SetFocus()
        Window:Refresh()
    end)

    searchBox = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
    searchBox:SetSize(WIDTH - 40 - PICKER_W - 12, 20)
    searchBox:SetAutoFocus(false)
    searchBox:HookScript("OnTextChanged", function() Window:Refresh() end)

    -- Prices, each list, and a new list.
    picker = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
    picker:SetWidth(PICKER_W)
    picker:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -26)
    picker:SetupMenu(function(_, root)
        root:CreateRadio("Prices", function() return view == nil end, function() showView(nil) end)
        for _, list in ipairs(ns.lists:All()) do
            local name = list.name
            root:CreateRadio(name, function() return view == name end, function() showView(name) end)
        end
        root:CreateButton("New list…", function()
            newListPrompt(function(list) showView(list.name) end)
        end)
    end)
    searchBox:SetPoint("LEFT", picker, "RIGHT", 12, 0)

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -56)
    frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 28)

    -- Column headers, over the price columns (the scroll bar takes the right 22 px).
    local prev
    headers = {}
    for i = NCOLS, 1, -1 do
        local h = frame.Inset:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        h:SetSize(COL_W, HEADER_HEIGHT)
        h:SetJustifyH("RIGHT")
        headers[i] = h
        if prev then
            h:SetPoint("RIGHT", prev, "LEFT", 0, 0)
        else
            h:SetPoint("TOPRIGHT", frame.Inset, "TOPRIGHT", -(22 + 6 + 4), -4)
        end
        prev = h
    end

    scrollBox = ns.ScrollList(frame.Inset, { extent = ROW_HEIGHT, init = initRow, top = 4 + HEADER_HEIGHT })

    frame.Empty = frame.Inset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.Empty:SetPoint("CENTER")
    frame.Empty:SetWidth(WIDTH - 60)

    frame.Footer = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.Footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 9)
    frame.Footer:SetJustifyH("LEFT")

    -- Bottom right, opposite the footer: list the neutral auction house's prices instead.
    neutralToggle = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    neutralToggle:SetSize(22, 22)
    neutralToggle.label = neutralToggle:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    neutralToggle.label:SetText("Neutral AH")
    neutralToggle.label:SetPoint("RIGHT", neutralToggle, "LEFT", -2, 0)
    neutralToggle:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -8, 3)
    local labelW = tonumber(neutralToggle.label:GetStringWidth()) or 60
    neutralToggle:SetHitRectInsets(-(labelW + 4), 0, 0, 0) -- the label clicks too
    neutralToggle:SetScript("OnClick", function() Window:Refresh() end)
    neutralToggle:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Neutral AH")
        GameTooltip:AddLine("List the prices of the neutral auction houses (Booty Bay, Gadgetzan, Everlook) instead of your faction's. Both factions' characters share them.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    neutralToggle:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.Footer:SetPoint("RIGHT", neutralToggle.label, "LEFT", -8, 0)

    -- The list view's footer: Rename, Delete and the total on the left, the AH tick opposite.
    showToggle = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    showToggle:SetSize(22, 22)
    showToggle.label = showToggle:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    showToggle.label:SetText("Show at AH")
    showToggle.label:SetPoint("RIGHT", showToggle, "LEFT", -2, 0)
    showToggle:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -8, 3)
    local showW = tonumber(showToggle.label:GetStringWidth()) or 60
    showToggle:SetHitRectInsets(-(showW + 4), 0, 0, 0)
    showToggle:SetScript("OnClick", function(self)
        if view then ns.lists:SetShown(view, self:GetChecked()) end
        changed()
    end)
    showToggle:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Show at AH")
        GameTooltip:AddLine("List what's still missing in the shopping panel at the auction house.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    showToggle:SetScript("OnLeave", function() GameTooltip:Hide() end)

    renameButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    renameButton:SetSize(64, 20)
    renameButton:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 10, 4)
    renameButton:SetText("Rename")
    renameButton:SetScript("OnClick", function()
        local old = view
        if not old then return end
        ns.Prompt({
            text = "New name for the list:",
            default = old,
            maxLetters = 40,
            onAccept = function(text)
                local list, why = ns.lists:Rename(old, strtrim(text or ""))
                if not list then
                    ns.Print("Can't rename it: " .. tostring(why) .. ".")
                    return
                end
                if view == old then view = list.name end
                if picker then picker:GenerateMenu() end
                changed()
            end,
        })
    end)
    deleteButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    deleteButton:SetSize(64, 20)
    deleteButton:SetPoint("LEFT", renameButton, "RIGHT", 4, 0)
    deleteButton:SetText("Delete")
    deleteButton:SetScript("OnClick", function()
        local old = view
        if not old then return end
        ns.Confirm(('Delete the shopping list "%s"?'):format(old), function()
            ns.lists:Delete(old)
            if view == old then showView(nil) end
            changed()
        end)
    end)
    totalText = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    totalText:SetPoint("LEFT", deleteButton, "RIGHT", 10, 0)
    totalText:SetPoint("RIGHT", showToggle.label, "LEFT", -8, 0)
    totalText:SetJustifyH("LEFT")
end

-- The view's lines, or (with text in the search box) the items matching it.
local function listRows(list)
    local rows, total, unpriced = {}, 0, false
    for _, item in ipairs(list.items) do
        local id = tonumber(item.key:match("^(%d+)"))
        local name = nameOf(item.key)
        local have = id and ns.Owned.Have(id) or 0
        local missing = math.max(0, item.want - have)
        local cost
        if missing > 0 then
            cost = ns.Owned.Cost(item.key, missing)
            if cost then total = total + cost else unpriced = true end
        end
        rows[#rows + 1] = { kind = "line", list = list.name, key = item.key, itemID = id, name = name or ("item:" .. item.key),
            unnamed = name == nil, want = item.want, have = have, missing = missing, cost = cost }
    end
    if unpriced then total = nil end
    return rows, total
end

function Window:Refresh()
    if not (frame and frame:IsShown()) then return end
    if focusedBox and not focusedBox:HasFocus() then focusedBox = nil end
    if focusedBox then deferred = true; return end
    if view and not ns.lists:Get(view) then view = nil end
    local list = view and ns.lists:Get(view)
    local query = searchBox:GetText()
    local searching = list and query ~= ""
    local rows, total = {}, nil
    if list then
        local group = ns.MarketGroup(false)
        if searching then
            rows = group and ns.Search.Rows(ns.db, group, query, nameOf, ns.Now()) or {}
            for _, r in ipairs(rows) do r.kind = "hit" end
        end
        local lines
        lines, total = listRows(list)
        if not searching then rows = lines end
        frame.Empty:SetText(searching and "Nothing matches." or "Empty list. Type an item name above to add it.")
    else
        local neutral = neutralToggle:GetChecked()
        local group = ns.MarketGroup(neutral)
        rows = group and ns.Search.Rows(ns.db, group, query, nameOf, ns.Now()) or {}
        for _, r in ipairs(rows) do r.kind = "price" end
        frame.Empty:SetText(query == "" and (neutral and "No neutral auction data yet. Scan at a neutral auction house."
            or "No auction data yet. Scan at the auction house.") or "Nothing matches.")
        local last = group and ns.db.data.groups[group] and ns.db.data.groups[group].lastScan
        frame.Footer:SetText(("%d items · Last full scan: %s"):format(#rows, last and ns.Ago(ns.Now() - last) or "never"))
    end
    scrollBox:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
    frame.Empty:SetShown(#rows == 0)

    local heads = list and LIST_HEADS or PRICE_HEADS
    for i = 1, NCOLS do headers[i]:SetText(searching and "" or heads[i]) end
    frame.Footer:SetShown(not list)
    neutralToggle:SetShown(not list)
    showToggle:SetShown(list ~= nil)
    renameButton:SetShown(list ~= nil)
    deleteButton:SetShown(list ~= nil)
    totalText:SetShown(list ~= nil)
    if list then
        showToggle:SetChecked(list.show ~= false)
        totalText:SetText("Total: " .. ns.MoneyText(total))
    end
end

-- New data and loaded item names arrive in bursts; redraw once per frame.
function Window:QueueRefresh()
    if pending or not (frame and frame:IsShown()) then return end
    pending = true
    C_Timer.After(0, function()
        pending = false
        Window:Refresh()
    end)
end

function Window:Toggle()
    if not frame then create() end
    frame:SetShown(not frame:IsShown())
end

function Window:Open(query)
    if not frame then create() end
    view = nil
    picker:GenerateMenu()
    searchBox:SetText(query or "")
    frame:Show()
    self:Refresh()
end

-- Open a list's view by name (case-insensitive); false when there is none.
function Window:OpenList(name)
    for _, list in ipairs(ns.lists:All()) do
        if list.name:lower() == name:lower() then
            if not frame then create() end
            frame:Show()
            showView(list.name)
            return true
        end
    end
    return false
end

ns.OnLoaded(function()
    if AuctionValueAPI then AuctionValueAPI.OnChange(function() Window:QueueRefresh() end) end
    ns.API.OnShoppingChanged(function() Window:QueueRefresh() end)
    -- The list view's Have/Cost follow the bags and GlobalInventory.
    local function listChanged() if view ~= nil then Window:QueueRefresh() end end
    if _G.GlobalInventoryAPI and GlobalInventoryAPI.OnChange then GlobalInventoryAPI.OnChange(listChanged) end
    ns.On("BAG_UPDATE_DELAYED", listChanged)
end)
