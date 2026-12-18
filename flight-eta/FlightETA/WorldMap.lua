-- Flight master pins on the world map's continent and zone maps (the world map shows
-- none on Forever), with the showOnWorldMap setting. Discovered ones only, unless
-- showUndiscovered is on: then the rest show greyed out, as on the /flighteta map.
-- Druids also see Nighthaven's druid-only flight masters, in druid orange.
-- FlightETAWorldMapPinMixin is global because WorldMap.xml (loaded after this file)
-- names it.
local _, ns = ...
local WorldMap = {}
ns.WorldMap = WorldMap

local TEMPLATE = "FlightETAWorldMapPinTemplate"
local ICON = "Interface\\TaxiFrame\\UI-Taxi-Icon-White" -- the planner's pin
local SIZE = 22

FlightETAWorldMapPinMixin = CreateFromMixins(MapCanvasPinMixin)

function FlightETAWorldMapPinMixin:OnLoad()
    self:UseFrameLevelType("PIN_FRAME_LEVEL_FLIGHT_POINT")
    self.Icon:SetTexture(ICON)
    self:SetSize(SIZE, SIZE)
end

-- The map calls this on every pin it hands out, and it calls SetPassThroughButtons,
-- which is restricted: from an addon's AcquirePin it's blocked ("Interface action
-- failed because of an AddOn", seen 2026-12-18). The pin takes no clicks anyway.
function FlightETAWorldMapPinMixin:CheckMouseButtonPassthrough() end

function FlightETAWorldMapPinMixin:OnAcquired(node)
    self.node = node
    local usable = node.discovered or node.druidTo
    self.Icon:SetDesaturated(not usable)
    if node.druidTo then
        self.Icon:SetVertexColor(1, 0.49, 0.04)
    elseif node.discovered then
        self.Icon:SetVertexColor(1, 1, 1)
    else
        self.Icon:SetVertexColor(0.5, 0.5, 0.5)
    end
    self:SetAlpha(usable and 1 or 0.6)
end

function FlightETAWorldMapPinMixin:OnMouseEnter()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.node.name, 1, 1, 1)
    local title, note = ns.FlightMasters.DruidNote(self.node)
    if title then
        GameTooltip:AddLine(title, 1, 0.49, 0.04)
        GameTooltip:AddLine(note, 1, 0.82, 0, true)
    elseif not self.node.discovered then
        GameTooltip:AddLine("Undiscovered", 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

function FlightETAWorldMapPinMixin:OnMouseLeave()
    GameTooltip:Hide()
end

-- Where a flight master is on a map (0–1), or nil if it's off the map. On its own
-- continent map the game's position; on a zone map, from its world position (Nodes).
local function position(n, continentMapID, mapID)
    if mapID == continentMapID then return n.x, n.y end
    local world = ns.Nodes[n.nodeID]
    if not world then return nil end
    local _, pos = C_Map.GetMapPosFromWorldPos(world.c, CreateVector2D(world.x, world.y), mapID)
    if not pos then return nil end
    local x, y = pos:GetXY()
    if x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
    return nil
end

local Provider = CreateFromMixins(MapCanvasDataProviderMixin)

function Provider:RemoveAllData()
    self:GetMap():RemoveAllPinsByTemplate(TEMPLATE)
end

function Provider:RefreshAllData()
    self:RemoveAllData()
    if not (ns.data and ns.settings and ns.settings.showOnWorldMap) then return end
    local mapID = self:GetMap():GetMapID()
    local info = mapID and C_Map.GetMapInfo(mapID)
    if not (info and (info.mapType == Enum.UIMapType.Continent or info.mapType == Enum.UIMapType.Zone)) then
        return
    end
    for _, c in ipairs(ns.FlightMasters.CONTINENTS) do
        for _, n in ipairs(ns.FlightMasters.List(c.mapID, ns.settings.showUndiscovered)) do
            local x, y = position(n, c.mapID, mapID)
            if x then self:GetMap():AcquirePin(TEMPLATE, n):SetPosition(x, y) end
        end
    end
end

function WorldMap.Refresh()
    if WorldMap.provider and WorldMap.provider:GetMap() then WorldMap.provider:RefreshAllData() end
end

ns.On("PLAYER_LOGIN", function()
    if not WorldMapFrame then return end
    WorldMap.provider = Provider
    WorldMapFrame:AddDataProvider(Provider)
end)

-- The flight map saves the discovered flight masters a frame after it opens (Flight.lua).
ns.On("TAXIMAP_OPENED", function() C_Timer.After(0.1, WorldMap.Refresh) end)
ns.On("TAXI_NODE_STATUS_CHANGED", WorldMap.Refresh)
