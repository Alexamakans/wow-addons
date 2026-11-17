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
-- undiscovered grey.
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

local function names(list)
    local out = {}
    for i, id in ipairs(list) do out[i] = ns.NodeName(id) end
    return table.concat(out, " to ")
end

local function notKnownText()
    return ("Route not known yet: open the flight map at %s."):format(ns.NodeName(start))
end

-- The trip's total, as on the flight map: "ETA 2:35", "ETA ~2:35", "ETA not timed yet".
local function totalText(r, ff)
    local t, estimated = ns.Timings.Trip(ns.data, r, ff)
    if not t then return "not timed yet" end
    return (estimated and "~" or "") .. ns.Timings.FormatTime(t)
end

-- The route's price as last seen at a flight master, "~" when estimated; nil if unseen.
local function costText(r, ff)
    local copper, estimated = ns.Routes.Cost(r, UnitGUID("player"), ff)
    if not copper then return nil end
    return (estimated and "~" or "") .. GetCoinTextureString(copper)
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
    if not n.discovered then GameTooltip:AddLine("Undiscovered", 0.6, 0.6, 0.6) end
    if start and start ~= n.nodeID then
        local r = ns.Routes.Get(ns.data, ns.FlightMasters.Signature(), start, n.nodeID)
        if r then
            local ff = ns.HasFrequentFlier()
            GameTooltip:AddLine("ETA " .. totalText(r, ff), 1, 1, 1)
            local cost = costText(r, ff)
            if cost then GameTooltip:AddLine("Cost " .. cost, 1, 1, 1) end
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
        elseif n.discovered then
            pin.Icon:SetVertexColor(1, 1, 1)
        else
            pin.Icon:SetVertexColor(0.5, 0.5, 0.5)
        end
        pin.Icon:SetDesaturated(not n.discovered)
        pin:SetAlpha(n.discovered and 1 or 0.6)
        local size = (n.nodeID == start or n.nodeID == dest) and PIN_PICKED or PIN
        pin:SetSize(size, size)
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", canvas, "TOPLEFT", pinXY(n))
        pin:Show()
    end
end

-- Lines between consecutive stops that have pins; a stop off this map is skipped.
local function drawRoute(r)
    for _, l in ipairs(lines) do l:Hide() end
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
end

-- Panel ------------------------------------------------------------------------

local function partText(p)
    local text = names(p.nodes) .. "  "
    if not p.seconds then return text .. "|cff999999not timed|r" end
    text = text .. (p.estimated and "~" or "") .. ns.Timings.FormatTime(p.seconds)
    if p.span then text = text .. " (span)" end
    return text
end

local function panelText(r)
    if not ns.FlightMasters.HasKnown(mapID) then
        local info = C_Map.GetMapInfo(mapID)
        return ("Open a flight master's map in %s first: that's where FlightETA learns which "
            .. "flight masters you've discovered and their routes."):format(info and info.name or "this continent")
    end
    if not (start and dest) or start == dest then
        return "Right-click a flight master to set the start, left-click to set the destination."
    end
    local out = { ("|cffffd100%s to %s|r"):format(ns.NodeName(start), ns.NodeName(dest)), "" }
    if not r then
        out[#out + 1] = notKnownText()
        return table.concat(out, "\n")
    end
    local ff = ns.HasFrequentFlier()
    for _, p in ipairs(ns.Timings.Parts(ns.data, r, ff)) do out[#out + 1] = partText(p) end
    out[#out + 1] = ""
    out[#out + 1] = "Total  " .. totalText(r, ff)
    local cost = costText(r, ff)
    out[#out + 1] = "Cost  " .. (cost or "|cff999999not seen yet: open the flight map at the start|r")
    out[#out + 1] = ff and "With Frequent Flier" or "Without Frequent Flier"
    out[#out + 1] = ""
    out[#out + 1] = "|cff999999~ estimate: converted Frequent Flier status, the other direction, "
        .. "or another character's price. span: legs timed together.|r"
    return table.concat(out, "\n")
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

    panel = frame.Inset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    panel:SetPoint("TOPLEFT", canvas, "TOPRIGHT", 12, -4)
    panel:SetWidth(PANEL_W - 20)
    panel:SetJustifyH("LEFT")
    panel:SetJustifyV("TOP")
    panel:SetSpacing(2)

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
    Planner:Redraw()
    if frame.sizing then return end
    -- Tall enough for the map and for the panel's text, whichever is taller.
    frame:SetSize(canvas:GetWidth() + PANEL_W + 20, math.max(canvas:GetHeight(), panel:GetStringHeight()) + 66)
end

-- Pins, the route and the panel, at the canvas's current size.
function Planner:Redraw()
    local r = route()
    drawPins()
    drawRoute(r)
    panel:SetText(panelText(r))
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
