-- The search window (/find): items your faction's vendors sell, best match first (all
-- of them, by name, before anything is typed). Click
-- an item to list its vendors, nearest first; click a vendor to put the map waypoint on
-- it. Rows come from Find.Items; this file only draws them.
-- Finding for another player (/find @First Last, or their right-click menu) measures from
-- where they stand when they are in your group, and each waypoint you set is offered to
-- them in a whisper with the map pin; you press Enter to send it.
local _, ns = ...
local Window = {}
ns.Window = Window

local WIDTH, VISIBLE_ROWS = 420, 15
local ROW_HEIGHT, ICON_SIZE = 22, 18
local HEIGHT = 82 + VISIBLE_ROWS * ROW_HEIGHT + 8
local INDENT = 28

local frame, scrollBox, searchBox
local expanded = {} -- itemID -> true, for the session
local target         -- npcID of the vendor the waypoint was last put on, with its name
local status = ""
local forPlayer      -- { name, unit }: finding on behalf of this player, or nil

local function distanceText(v)
    if v.distance then return ("%d yd"):format(v.distance + 0.5) end
    if v.mapID then return "elsewhere" end
    return "no position"
end

local function priceText(price)
    if price == nil then return "" end
    if price < 0 then return "special cost" end
    return GetMoneyString(price, true)
end

-- Opens a whisper to the player we're finding for, with the map pin and the item's link.
-- Nothing is sent until they press Enter. An item the client hasn't loaded yet has no link:
-- it is loaded first, and after LINK_WAIT seconds without it the name is used instead.
-- Only the latest share opens a whisper.
local LINK_WAIT = 1
local shareToken = 0

local function share(v, itemID, itemName)
    local pin = C_Map.GetUserWaypointHyperlink()
    if not pin then return end
    local who = forPlayer.name
    shareToken = shareToken + 1
    local token = shareToken
    local function open(itemLink)
        if token ~= shareToken then return end
        shareToken = shareToken + 1 -- done: the other path (load or timeout) does nothing
        local text = ("%s sells %s here: %s"):format(v.name or "A vendor", itemLink or itemName or "it", pin)
        ChatFrameUtil.SendTellWithMessage(who, text)
    end
    local _, itemLink = C_Item.GetItemInfo(itemID)
    if itemLink then return open(itemLink) end
    local item = Item:CreateFromItemID(itemID)
    item:ContinueOnItemLoad(function() open(item:GetItemLink()) end)
    C_Timer.After(LINK_WAIT, function() open(nil) end)
end

local function setWaypoint(v, itemID, itemName)
    local where = ns.Position.MapName(v.mapID) or "?"
    if ns.Position.SetWaypoint(v) then
        target = v.npcID
        status = ("Waypoint: %s, %s (%s)"):format(v.name or "?", where, distanceText(v))
        if forPlayer then share(v, itemID, itemName) end
    elseif v.mapID then
        status = ("Can't put a waypoint on %s in %s."):format(v.name or "?", where)
    else
        status = ("%s's position is unknown (seen inside an instance)."):format(v.name or "?")
    end
end

local function showTooltip(row)
    local data = row.data
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if data.kind == "item" then
        GameTooltip:SetItemByID(data.itemID)
    else
        GameTooltip:AddLine(data.vendor.name or "?")
        GameTooltip:AddLine(ns.Position.MapName(data.vendor.mapID) or "Unknown place", 1, 1, 1)
        if data.vendor.x then
            GameTooltip:AddLine(("%.1f, %.1f"):format(data.vendor.x * 100, data.vendor.y * 100), 0.8, 0.8, 0.8)
        end
        GameTooltip:AddLine("Click to set a waypoint.", 0.5, 0.8, 1)
    end
    GameTooltip:Show()
end

local function onRowClick(row)
    local data = row.data
    if data.kind == "item" then
        local _, link = C_Item.GetItemInfo(data.itemID)
        if link and HandleModifiedItemClick(link) then return end
        expanded[data.itemID] = not expanded[data.itemID] or nil
    else
        setWaypoint(data.vendor, data.itemID, data.itemName)
    end
    Window:Refresh()
end

local function buildRow(row)
    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetSize(ICON_SIZE, ICON_SIZE)
    row.Icon:SetPoint("LEFT", 4, 0)

    row.Right = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Right:SetPoint("RIGHT", -6, 0)
    row.Right:SetJustifyH("RIGHT")

    row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)

    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", onRowClick)
end

local function initRow(row, data)
    if not row.Icon then buildRow(row) end
    row.data = data
    row.Name:ClearAllPoints()
    row.Name:SetPoint("RIGHT", row.Right, "LEFT", -6, 0)
    if data.kind == "item" then
        row.Icon:SetTexture(C_Item.GetItemIconByID(data.itemID))
        row.Icon:Show()
        row.Name:SetPoint("LEFT", row.Icon, "RIGHT", 6, 0)
        row.Name:SetFontObject("GameFontNormal")
        local color = ITEM_QUALITY_COLORS[C_Item.GetItemQualityByID(data.itemID) or 1]
        if color then row.Name:SetTextColor(color.r, color.g, color.b) else row.Name:SetTextColor(1, 1, 1) end
        row.Name:SetText(data.name)
        local nearest = data.vendors[1]
        row.Right:SetText(("|cff999999%d vendor%s · |r%s"):format(#data.vendors, #data.vendors == 1 and "" or "s",
            distanceText(nearest)))
    else
        local v = data.vendor
        row.Icon:Hide()
        row.Name:SetPoint("LEFT", row, "LEFT", INDENT, 0)
        row.Name:SetFontObject("GameFontHighlightSmall")
        if v.npcID == target then row.Name:SetTextColor(0.5, 0.8, 1) else row.Name:SetTextColor(1, 1, 1) end
        row.Name:SetText(("%s|cff999999 — %s|r"):format(v.name or "?", ns.Position.MapName(v.mapID) or "?"))
        row.Right:SetText(("|cff999999%s · |r%s"):format(priceText(v.price), distanceText(v)))
    end
end

local function savePosition()
    local point, _, _, x, y = frame:GetPoint()
    ns.settings.windowPoint, ns.settings.windowX, ns.settings.windowY = point, x, y
end

local function create()
    frame = CreateFrame("Frame", "VendorFinderFrame", UIParent, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_HideButtonBar(frame)
    frame:SetTitle("VendorFinder")
    frame:SetSize(WIDTH, HEIGHT)
    local s = ns.settings
    frame:SetPoint(s.windowPoint, UIParent, s.windowPoint, s.windowX, s.windowY)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        savePosition()
    end)
    -- Typing goes straight into the search box. A whisper opened afterwards (sharing a
    -- pin) takes the keyboard from it, since it comes later.
    frame:SetScript("OnShow", function()
        searchBox:SetFocus()
        Window:Refresh()
    end)
    frame:SetScript("OnHide", function() setFor(nil) end)
    frame:Hide()
    table.insert(UISpecialFrames, "VendorFinderFrame") -- Esc closes it

    searchBox = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
    searchBox:SetSize(WIDTH - 40, 20)
    searchBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -30)
    searchBox:SetAutoFocus(false)
    searchBox:HookScript("OnTextChanged", function() Window:Refresh() end)

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -56)
    frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 28)

    scrollBox = CreateFrame("Frame", nil, frame.Inset, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", 4, -4)
    scrollBox:SetPoint("BOTTOMRIGHT", -22, 4)
    local scrollBar = CreateFrame("EventFrame", nil, frame.Inset, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 6, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 6, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(ROW_HEIGHT)
    view:SetElementInitializer("Button", initRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

    frame.Empty = frame.Inset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.Empty:SetPoint("CENTER")
    frame.Empty:SetWidth(WIDTH - 60)

    frame.Footer = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.Footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 9)
    frame.Footer:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
    frame.Footer:SetJustifyH("LEFT")
    frame.Footer:SetWordWrap(false)
end

-- Where distances are measured from, and a note when that isn't the player we're finding
-- for (the game only gives positions for your party and raid).
local function origin()
    if not forPlayer then return ns.Position.Player() end
    local pos = forPlayer.unit and ns.Position.Unit(forPlayer.unit)
    if pos then return pos end
    return ns.Position.Player(), ("%s isn't in your group, so distances are from you."):format(forPlayer.name)
end

local function search()
    return ns.Find.Items(ns.store, ns.Faction(), searchBox:GetText(), (origin()))
end

function Window:Refresh()
    if not (frame and frame:IsShown()) then return end
    local items = search()
    local rows = {}
    for _, item in ipairs(items) do
        rows[#rows + 1] = { kind = "item", itemID = item.itemID, name = item.name, vendors = item.vendors }
        if expanded[item.itemID] then
            for _, v in ipairs(item.vendors) do
                rows[#rows + 1] = { kind = "vendor", vendor = v, itemID = item.itemID, itemName = item.name }
            end
        end
    end
    scrollBox:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
    if #rows == 0 then
        frame.Empty:SetText(searchBox:GetText():match("%S")
            and "No vendor you've visited sells that."
            or "No vendors recorded yet. A vendor is remembered when you open its window.")
    end
    frame.Empty:SetShown(#rows == 0)
    local _, note = origin()
    frame.Footer:SetText(status ~= "" and status or note or "")
end

local function setFor(name, unit)
    forPlayer = name and { name = name, unit = unit or ns.Position.GroupUnit(name) } or nil
    frame:SetTitle(forPlayer and ("VendorFinder — for " .. name) or "VendorFinder")
end

-- Opens the window with a note in its footer.
function Window:Hint(text)
    if not frame then create() end
    setFor(nil)
    frame:Show()
    status = text
    self:Refresh()
end

function Window:Toggle()
    if not frame then create() end
    setFor(nil)
    frame:SetShown(not frame:IsShown())
end

-- Opens the window searching for query, for yourself or, given forName (and the unit
-- token when known, e.g. from a unit menu), on behalf of that player. The best match is
-- expanded and, if the option is on, the waypoint goes on its nearest vendor. With no
-- query, the window opens on the full list.
function Window:Find(query, forName, forUnit)
    if not frame then create() end
    frame:Show()
    setFor(forName, forUnit)
    searchBox:SetText(query or "")
    status = ""
    local best = (query or ""):match("%S") and search()[1]
    if best then
        expanded[best.itemID] = true
        local nearest = ns.Find.Nearest(best)
        if ns.settings.waypointOnFind and nearest then
            setWaypoint(nearest, best.itemID, best.name)
        elseif not nearest then
            status = "None of its vendors has a known position."
        end
    end
    self:Refresh()
end
