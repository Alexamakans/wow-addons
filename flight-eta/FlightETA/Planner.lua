-- The route planner (/flighteta): a continent map with its flight masters. Right-click
-- one for the start, left-click one for the destination; the panel shows the game's
-- route between them (as last seen at a flight master, Routes), each leg's time and the
-- total. Undiscovered flight masters show only with the showUndiscovered setting.
local _, ns = ...
local Planner = {}
ns.Planner = Planner

local PANEL_W, PIN, PIN_PICKED = 250, 14, 20
local MIN_MAP_W, MAX_MAP_W = 400, 1800 -- the map's width, set by resizing the window
-- The flight map's white pin, tinted: start green, destination gold, others white,
-- druid-only orange, undiscovered grey.
local ICON = "Interface\\TaxiFrame\\UI-Taxi-Icon-White"

local frame, canvas, panel
local tiles, pins, lines = {}, {}, {}
local mapID           -- the continent shown
local nodes = {}      -- the pins' flight masters (FlightMasters.List)
local start, dest     -- picked node IDs

local function nodeOf(id)
    for _, n in ipairs(nodes) do
        if n.nodeID == id then return n end
    end
end

-- The game's route from start to dest, or nil when it hasn't been seen.
local function route()
    if not (start and dest) or start == dest then return nil end
    return ns.Routes.Get(ns.data, ns.FlightMasters.Signature(), start, dest)
end

local FREQUENT_FLIER = 1225490
local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t"
local CROSS = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:14|t"
local ROW_H = 18
local GREY, PROBLEM = { 0.6, 0.6, 0.6 }, { 0.85, 0.45, 0.4 }

local function notKnownText()
    return ("Open the flight map at %s to learn this route."):format(ns.PlannerModel.ShortName(ns.NodeName(start)))
end

-- The trip's total for a pin's tooltip: "2:35", "~2:35", "not timed yet".
local function totalText(r, ff)
    local t, estimated = ns.Timings.Trip(ns.data, r, ff)
    if not t then return "not timed yet" end
    return (estimated and "~" or "") .. ns.Timings.FormatTime(t)
end

local function money(copper)
    return GetMoneyString(copper, true)
end

-- What the panel shows for a route (nil route: not known), PlannerModel.Build.
local function model(r)
    local ff = ns.HasFrequentFlier()
    local copper, _, why
    if r then copper, _, why = ns.Routes.Cost(r, UnitGUID("player"), ff) end
    return ns.PlannerModel.Build({
        startName = ns.NodeName(start), destName = ns.NodeName(dest), route = r,
        parts = r and ns.Timings.Parts(ns.data, r, ff), nameOf = ns.NodeName,
        cost = copper, costWhy = why, money = money,
    }), ff
end

-- Map art ----------------------------------------------------------------------

local function drawArt()
    for _, t in ipairs(tiles) do t:Hide() end
    local layer = C_Map.GetMapArtLayers(mapID)
    layer = layer and layer[1]
    if not layer then return end
    local width = ns.settings.plannerMapWidth
    local scale = width / layer.layerWidth
    canvas:SetSize(width, layer.layerHeight * scale)
    local textures = C_Map.GetMapArtLayerTextures(mapID, 1) or {}
    local cols = math.ceil(layer.layerWidth / layer.tileWidth)
    local rows = math.ceil(layer.layerHeight / layer.tileHeight)
    local w, h = layer.tileWidth * scale, layer.tileHeight * scale
    local i = 0
    for row = 0, rows - 1 do
        for col = 0, cols - 1 do
            i = i + 1
            local t = tiles[i] or canvas:CreateTexture(nil, "BACKGROUND")
            tiles[i] = t
            t:SetTexture(textures[i])
            t:SetSize(w, h)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", canvas, "TOPLEFT", col * w, -row * h)
            t:Show()
        end
    end
end

-- Pins and route ---------------------------------------------------------------

local function pinXY(n)
    return n.x * canvas:GetWidth(), -n.y * canvas:GetHeight()
end

local function showTooltip(pin)
    local n = pin.node
    GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
    GameTooltip:AddLine(n.name, 1, 1, 1)
    local title, note = ns.FlightMasters.DruidNote(n)
    if title then
        GameTooltip:AddLine(title, 1, 0.49, 0.04)
        GameTooltip:AddLine(note, 1, 0.82, 0, true)
    elseif not n.discovered then
        GameTooltip:AddLine("Undiscovered", 0.6, 0.6, 0.6)
    end
    if start and start ~= n.nodeID then
        local r = ns.Routes.Get(ns.data, ns.FlightMasters.Signature(), start, n.nodeID)
        if r then
            local ff = ns.HasFrequentFlier()
            GameTooltip:AddLine("ETA " .. totalText(r, ff), 1, 1, 1)
            local copper, estimated = ns.Routes.Cost(r, UnitGUID("player"), ff)
            if copper then GameTooltip:AddLine("Cost " .. (estimated and "~" or "") .. money(copper), 1, 1, 1) end
        else
            GameTooltip:AddLine(notKnownText(), 0.6, 0.6, 0.6, true)
        end
    end
    GameTooltip:AddLine("Left-click: destination. Right-click: start.", 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

local function pinClicked(pin, button)
    if button == "RightButton" then start = pin.node.nodeID else dest = pin.node.nodeID end
    Planner:Refresh()
    showTooltip(pin)
end

local function getPin(i)
    local pin = pins[i]
    if pin then return pin end
    pin = CreateFrame("Button", nil, canvas)
    pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    pin:SetFrameLevel(canvas:GetFrameLevel() + 5)
    pin.Icon = pin:CreateTexture(nil, "ARTWORK")
    pin.Icon:SetAllPoints()
    pin:SetScript("OnClick", pinClicked)
    pin:SetScript("OnEnter", showTooltip)
    pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pins[i] = pin
    return pin
end

local function drawPins()
    for _, pin in ipairs(pins) do pin:Hide() end
    for i, n in ipairs(nodes) do
        local pin = getPin(i)
        pin.node = n
        pin.Icon:SetTexture(ICON)
        if n.nodeID == start then
            pin.Icon:SetVertexColor(0.2, 1, 0.2)
        elseif n.nodeID == dest then
            pin.Icon:SetVertexColor(1, 0.82, 0)
        elseif n.druidTo then
            pin.Icon:SetVertexColor(1, 0.49, 0.04)
        elseif n.discovered then
            pin.Icon:SetVertexColor(1, 1, 1)
        else
            pin.Icon:SetVertexColor(0.5, 0.5, 0.5)
        end
        local usable = n.discovered or n.druidTo
        pin.Icon:SetDesaturated(not usable)
        pin:SetAlpha(usable and 1 or 0.6)
        local size = (n.nodeID == start or n.nodeID == dest) and PIN_PICKED or PIN
        pin:SetSize(size, size)
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", canvas, "TOPLEFT", pinXY(n))
        pin:Show()
    end
end

-- Lines between consecutive stops that have pins; a stop off this map is skipped. The
-- trip's total sits beside the destination's pin, above the pins.
local etaLabel
local function drawRoute(r, total)
    for _, l in ipairs(lines) do l:Hide() end
    if etaLabel then etaLabel:Hide() end
    if not r then return end
    local count = 0
    for i = 1, #r - 1 do
        local a, b = nodeOf(r[i]), nodeOf(r[i + 1])
        if a and b then
            count = count + 1
            local l = lines[count] or canvas:CreateLine(nil, "ARTWORK")
            lines[count] = l
            l:SetThickness(3)
            l:SetColorTexture(1, 0.82, 0.2, 0.9)
            l:SetStartPoint("TOPLEFT", canvas, pinXY(a))
            l:SetEndPoint("TOPLEFT", canvas, pinXY(b))
            l:Show()
        end
    end
    local d = nodeOf(dest)
    if not (total and d) then return end
    if not etaLabel then
        etaLabel = CreateFrame("Frame", nil, canvas)
        etaLabel:SetFrameLevel(canvas:GetFrameLevel() + 8) -- pins are at +5
        etaLabel.Bg = etaLabel:CreateTexture(nil, "BACKGROUND")
        etaLabel.Bg:SetAllPoints()
        etaLabel.Bg:SetColorTexture(0, 0, 0, 0.7)
        etaLabel.Text = etaLabel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        etaLabel.Text:SetPoint("CENTER")
    end
    etaLabel.Text:SetText(total)
    etaLabel:SetSize(etaLabel.Text:GetStringWidth() + 10, 18)
    local x, y = pinXY(d)
    etaLabel:ClearAllPoints()
    if x + PIN_PICKED / 2 + 4 + etaLabel:GetWidth() > canvas:GetWidth() then -- no room on the right
        etaLabel:SetPoint("RIGHT", canvas, "TOPLEFT", x - PIN_PICKED / 2 - 4, y)
    else
        etaLabel:SetPoint("LEFT", canvas, "TOPLEFT", x + PIN_PICKED / 2 + 4, y)
    end
    etaLabel:Show()
end

-- Panel ------------------------------------------------------------------------

local function tooltip(owner, lines)
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    for i, line in ipairs(lines) do
        if i == 1 then GameTooltip:AddLine(line, 1, 1, 1, true) else GameTooltip:AddLine(line, nil, nil, nil, true) end
    end
    GameTooltip:Show()
end

local function hideTooltip() GameTooltip:Hide() end

local function setColor(fs, color)
    if color then fs:SetTextColor(color[1], color[2], color[3]) else fs:SetTextColor(1, 1, 1) end
end

-- A row of the timeline: a stop (pin icon, name) or a leg (line, time). Hover: the full
-- name, or why a time is an estimate. The rows sit in a scroll frame (timeline) that
-- fills the panel under the header down to the map's bottom; a thin bar shows when they
-- don't fit, and the mouse wheel scrolls them.
local rows = {}
local timeline
local SCROLL_W = 12  -- room kept at the right for the scroll bar
local MIN_TIMELINE = 3 * ROW_H
local function getRow(i)
    if rows[i] then return rows[i] end
    local row = CreateFrame("Frame", nil, timeline.child)
    row:SetSize(PANEL_W - 20 - SCROLL_W, ROW_H)
    row:EnableMouse(true)
    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetTexture(ICON)
    row.Icon:SetSize(12, 12)
    row.Icon:SetPoint("LEFT", 2, 0)
    row.Line = row:CreateTexture(nil, "ARTWORK", nil, -1) -- under the stop's icon
    row.Line:SetColorTexture(1, 0.82, 0.2, 0.9)
    row.Line:SetSize(2, ROW_H)
    row.Line:SetPoint("LEFT", 7, 0)
    row.Text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.Text:SetPoint("LEFT", 20, 0)
    row.Text:SetPoint("RIGHT", -4, 0)
    row.Text:SetJustifyH("LEFT")
    row.Text:SetWordWrap(false)
    row.Time = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.Time:SetPoint("RIGHT", -4, 0)
    row:SetScript("OnEnter", function(self)
        if self.tipTitle then tooltip(self, { self.tipTitle, self.tip }) end
    end)
    row:SetScript("OnLeave", hideTooltip)
    rows[i] = row
    return row
end

-- The rows from top (px under the panel's top) down; key: the route shown, a new one
-- scrolls back to the top. Returns the panel height used.
local function drawRows(list, top, key)
    for _, row in ipairs(rows) do row:Hide() end
    local content = #list * ROW_H
    local height = math.max(MIN_TIMELINE, canvas:GetHeight() - top - 6)
    timeline:ClearAllPoints()
    timeline:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -top)
    timeline:SetSize(PANEL_W - 20 - SCROLL_W, height)
    timeline.child:SetSize(PANEL_W - 20 - SCROLL_W, math.max(1, content))
    if key ~= timeline.key then
        timeline.key = key
        timeline:SetVerticalScroll(0)
    end
    local range = math.max(0, content - height)
    if timeline:GetVerticalScroll() > range then timeline:SetVerticalScroll(range) end
    timeline.bar:SetShown(range > 0.5)
    timeline:SetShown(#list > 0)
    for i, r in ipairs(list) do
        local row = getRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", timeline.child, "TOPLEFT", 0, -((i - 1) * ROW_H))
        local stop = r.kind == "stop"
        row.Icon:SetShown(stop)
        row.Line:SetShown(not stop or r.skipped)
        row.Icon:SetVertexColor(1, 1, 1)
        if stop then
            row.Text:SetText(r.name)
            setColor(row.Text, r.skipped and GREY)
            row.Time:SetText("")
            row.tipTitle, row.tip = r.full, r.skipped and "Passed on the way." or nil
        else
            row.Text:SetText("")
            row.Time:SetText(r.time)
            setColor(row.Time, r.time == "--:--" and GREY)
            row.tipTitle, row.tip = r.tip and r.time, r.tip
        end
        row:Show()
    end
    return top + math.min(content, height)
end

-- Fills the panel and returns its height.
local function drawPanel(m, ff, message)
    local p = panel
    for _, w in ipairs({ p.Title, p.Total, p.Cost, p.Note, p.FF }) do w:Hide() end
    if message then
        p.Note:ClearAllPoints()
        p.Note:SetPoint("TOPLEFT", 0, 0)
        p.Note:SetText(message)
        p.Note:Show()
        drawRows({}, 0)
        return p.Note:GetStringHeight()
    end
    p.Title:SetText(m.title)
    p.Title:Show()
    local y = p.Title:GetStringHeight() + 6
    p.Total:ClearAllPoints()
    p.Total:SetPoint("TOPLEFT", 0, -y)
    if m.state == "ok" then
        p.Total:SetText(m.total)
        setColor(p.Total, nil)
    else
        p.Total:SetText(m.state == "unknown" and "Route not known" or "Not timed yet")
        setColor(p.Total, PROBLEM)
    end
    p.Total:Show()
    if m.cost then
        p.Cost.Text:SetText(m.cost)
        p.Cost:SetSize(p.Cost.Text:GetStringWidth(), p.Total:GetStringHeight())
        p.Cost:ClearAllPoints()
        p.Cost:SetPoint("TOPRIGHT", p, "TOPRIGHT", -4, -y)
        p.Cost.tip = m.costTip
        p.Cost:Show()
    end
    y = y + p.Total:GetStringHeight() + 4
    if m.state == "unknown" then
        p.Note:ClearAllPoints()
        p.Note:SetPoint("TOPLEFT", 0, -y)
        p.Note:SetText(notKnownText())
        p.Note:Show()
        drawRows({}, 0)
        return y + p.Note:GetStringHeight()
    end
    local link = C_Spell.GetSpellLink and C_Spell.GetSpellLink(FREQUENT_FLIER)
    p.FF.Text:SetText((link or "Frequent Flier") .. " " .. (ff and CHECK or CROSS))
    p.FF.hasLink = link ~= nil
    p.FF:SetSize(PANEL_W - 20, 18)
    p.FF:ClearAllPoints()
    p.FF:SetPoint("TOPLEFT", 0, -y)
    p.FF:Show()
    y = y + 18 + 8
    return drawRows(m.rows, y, start .. ">" .. dest)
end

local function ffNote()
    return ns.HasFrequentFlier() and "You have it; times and prices include it."
        or "You don't have it."
end

local function createPanel()
    panel = CreateFrame("Frame", nil, frame.Inset)
    panel:SetPoint("TOPLEFT", canvas, "TOPRIGHT", 12, -4)
    panel:SetSize(PANEL_W - 20, 10)
    timeline = CreateFrame("ScrollFrame", nil, panel)
    timeline.child = CreateFrame("Frame", nil, timeline)
    timeline.child:SetSize(1, 1)
    timeline:SetScrollChild(timeline.child)
    timeline.bar = CreateFrame("EventFrame", nil, timeline, "MinimalScrollBar")
    timeline.bar:SetPoint("TOPLEFT", timeline, "TOPRIGHT", 2, 0)
    timeline.bar:SetPoint("BOTTOMLEFT", timeline, "BOTTOMRIGHT", 2, 0)
    timeline.bar:Hide()
    ScrollUtil.InitScrollFrameWithScrollBar(timeline, timeline.bar) -- also the mouse wheel
    timeline:SetPanExtent(2 * ROW_H)
    timeline:EnableMouseWheel(true)
    timeline:Hide()
    panel.Title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    panel.Title:SetPoint("TOPLEFT")
    panel.Title:SetWidth(PANEL_W - 24)
    panel.Title:SetJustifyH("LEFT")
    panel.Total = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    panel.Total:SetJustifyH("LEFT")
    panel.Cost = CreateFrame("Frame", nil, panel)
    panel.Cost.Text = panel.Cost:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
    panel.Cost.Text:SetPoint("RIGHT")
    panel.Cost:EnableMouse(true)
    panel.Cost:SetScript("OnEnter", function(self)
        if self.tip then tooltip(self, { self.Text:GetText(), self.tip }) end
    end)
    panel.Cost:SetScript("OnLeave", hideTooltip)
    panel.Note = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    panel.Note:SetWidth(PANEL_W - 24)
    panel.Note:SetJustifyH("LEFT")
    setColor(panel.Note, GREY)
    -- Frequent Flier: the spell's link (hover for the game's tooltip) and a check or cross.
    panel.FF = CreateFrame("Frame", nil, panel)
    panel.FF:SetHyperlinksEnabled(true)
    panel.FF.Text = panel.FF:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    panel.FF.Text:SetPoint("LEFT")
    panel.FF:SetScript("OnHyperlinkEnter", function(self, link)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetHyperlink(link)
        GameTooltip:AddLine(ffNote(), 0.6, 0.8, 1, true)
        GameTooltip:Show()
    end)
    panel.FF:SetScript("OnHyperlinkLeave", hideTooltip)
    panel.FF:SetScript("OnEnter", function(self) -- only without a link: the link has its own
        if not self.hasLink then tooltip(self, { "Frequent Flier", ffNote() }) end
    end)
    panel.FF:SetScript("OnLeave", hideTooltip)
end

-- Window -----------------------------------------------------------------------

-- The discovered flight master nearest the player, if the player is on this continent.
local function nearestStart()
    if ns.FlightMasters.PlayerContinent() ~= mapID then return nil end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then return nil end
    local px, py = pos:GetXY()
    local best, bestD
    for _, n in ipairs(nodes) do
        if n.discovered then
            local dx, dy = (n.x - px) * canvas:GetWidth(), (n.y - py) * canvas:GetHeight()
            local d = dx * dx + dy * dy
            if not bestD or d < bestD then best, bestD = n.nodeID, d end
        end
    end
    return best
end

local function showContinent(id)
    mapID = id
    start, dest = nil, nil
    drawArt()
    nodes = ns.FlightMasters.List(mapID, ns.settings.showUndiscovered)
    start = nearestStart()
    for _, b in ipairs(frame.Tabs) do b:SetEnabled(b.mapID ~= mapID) end
    Planner:Refresh()
end

local function create()
    frame = CreateFrame("Frame", "FlightETAPlanner", UIParent, "ButtonFrameTemplate")
    frame:Hide()
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_HideButtonBar(frame)
    frame:SetTitle("FlightETA")
    frame:SetFrameStrata("HIGH")
    frame:SetPoint("CENTER")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    table.insert(UISpecialFrames, "FlightETAPlanner") -- Esc closes it

    frame.Tabs = {}
    local prev
    for _, c in ipairs(ns.FlightMasters.CONTINENTS) do
        local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        local info = C_Map.GetMapInfo(c.mapID)
        b:SetText(info and info.name or c.name)
        b:SetSize(140, 22)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", 12, -28) end
        b.mapID = c.mapID
        b:SetScript("OnClick", function() showContinent(c.mapID) end)
        frame.Tabs[#frame.Tabs + 1] = b
        prev = b
    end

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -54)
    frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 6)

    canvas = CreateFrame("Frame", nil, frame.Inset)
    canvas:SetPoint("TOPLEFT", 4, -4)
    canvas:SetSize(ns.settings.plannerMapWidth, ns.settings.plannerMapWidth * 2 / 3)
    canvas:SetClipsChildren(true) -- the last row and column of tiles run past the art

    createPanel()

    -- Drag the corner to resize: the width sets the map's size, the height follows it.
    frame:SetResizable(true)
    frame:SetResizeBounds(MIN_MAP_W + PANEL_W + 20, 200, MAX_MAP_W + PANEL_W + 20, 2000)
    local grabber = CreateFrame("Button", nil, frame)
    grabber:SetSize(16, 16)
    grabber:SetPoint("BOTTOMRIGHT", -4, 4)
    grabber:SetFrameLevel(frame:GetFrameLevel() + 10)
    grabber:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grabber:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grabber:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grabber:SetScript("OnMouseDown", function()
        frame.sizing = true
        frame:StartSizing("BOTTOMRIGHT")
    end)
    grabber:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        frame.sizing = false
        Planner:Refresh()
    end)
    frame:SetScript("OnSizeChanged", function(_, width)
        if not frame.sizing then return end
        local w = math.floor(math.max(MIN_MAP_W, math.min(MAX_MAP_W, width - PANEL_W - 20)))
        if w == ns.settings.plannerMapWidth then return end
        ns.settings.plannerMapWidth = w
        drawArt()
        Planner:Redraw()
    end)

    frame:SetScript("OnShow", function()
        showContinent(ns.FlightMasters.PlayerContinent() or mapID or ns.FlightMasters.CONTINENTS[1].mapID)
    end)
end

-- Redraws pins, the route and the panel (after a pick, a setting, a new route).
function Planner:Refresh()
    if not (frame and frame:IsShown() and mapID) then return end
    nodes = ns.FlightMasters.List(mapID, ns.settings.showUndiscovered)
    if dest and not nodeOf(dest) then dest = nil end
    if start and not nodeOf(start) then start = nil end
    local height = Planner:Redraw()
    if frame.sizing then return end
    -- As tall as the map (the timeline scrolls), or the panel's header and a few rows if taller.
    frame:SetSize(canvas:GetWidth() + PANEL_W + 20, math.max(canvas:GetHeight(), height) + 70)
end

-- Pins, the route and the panel, at the canvas's current size. Returns the panel's
-- height.
function Planner:Redraw()
    drawPins()
    if not ns.FlightMasters.HasKnown(mapID) then
        drawRoute(nil)
        local info = C_Map.GetMapInfo(mapID)
        return drawPanel(nil, nil, ("Open a flight master's map in %s first, so FlightETA "
            .. "learns your flight masters and routes."):format(info and info.name or "this continent"))
    end
    if not (start and dest) or start == dest then
        drawRoute(nil)
        return drawPanel(nil, nil, "Right-click a flight master for the start, left-click for the destination.")
    end
    local r = route()
    local m, ff = model(r)
    drawRoute(r, m.total)
    return drawPanel(m, ff)
end

function Planner:Toggle()
    if not ns.data then return end
    if not frame then create() end
    frame:SetShown(not frame:IsShown())
end

-- New routes are saved a frame after the flight map opens (Flight.lua); a discovery
-- changes which routes apply.
ns.On("TAXIMAP_OPENED", function() C_Timer.After(0.1, function() Planner:Refresh() end) end)
ns.On("TAXI_NODE_STATUS_CHANGED", function() Planner:Refresh() end)
