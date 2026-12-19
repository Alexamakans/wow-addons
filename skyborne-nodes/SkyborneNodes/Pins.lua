-- Pins on the world map's zone maps, through a data provider like Blizzard's own.
-- SkyborneNodesPinMixin is global because Pins.xml (loaded after this file) names it.
local _, ns = ...

local Pins = {}
ns.Pins = Pins

local TEMPLATE = "SkyborneNodesPinTemplate"
local ICON = "MagePortalAlliance" -- SLLCM uses it on Forever; check it renders
local UNCONFIRMED_ALPHA = 0.5

SkyborneNodesPinMixin = CreateFromMixins(MapCanvasPinMixin)

function SkyborneNodesPinMixin:OnLoad()
    self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
    self.Icon:SetAtlas(ICON)
end

function SkyborneNodesPinMixin:OnAcquired(node, faction)
    self.node, self.faction = node, faction
    local size = ns.settings.pinSize
    self:SetSize(size, size)
    self.Icon:SetAlpha(node.confirmed and 1 or UNCONFIRMED_ALPHA)
end

function SkyborneNodesPinMixin:OnMouseEnter()
    local node, C = self.node, ns.C
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip_SetTitle(GameTooltip, C.NODE_NAMES[self.faction])
    if node.confirmed then
        GameTooltip_AddNormalLine(GameTooltip, "Confirmed by " .. C.RACIAL_NAMES[self.faction])
    else
        GameTooltip_AddNormalLine(GameTooltip,
            ("Seen nearby (within about %d yd)"):format(ns.Learn.Range()))
    end
    GameTooltip_AddNormalLine(GameTooltip, "Sightings: " .. #node.obs)
    GameTooltip_AddInstructionLine(GameTooltip, "Right-click to forget this node")
    GameTooltip:Show()
end

function SkyborneNodesPinMixin:OnMouseLeave()
    GameTooltip:Hide()
end

-- Keep right-clicks (the map passes them through to zoom out by default) for the
-- menu. The map calls this on every pin it hands out, and Blizzard's version calls
-- SetPassThroughButtons, which is restricted: from an addon's AcquirePin it's blocked
-- in combat ("Interface action failed because of an AddOn", taint.log 2026-12-19).
-- A new frame passes no buttons through, and nothing here ever sets any.
function SkyborneNodesPinMixin:CheckMouseButtonPassthrough() end

-- The map calls this when a click is released over the pin.
function SkyborneNodesPinMixin:OnClick(button)
    if button ~= "RightButton" then return end
    local node, faction = self.node, self.faction
    MenuUtil.CreateContextMenu(self, function(_, root)
        root:CreateButton("Forget this node", function()
            ns.Store.Forget(ns.data, faction, node)
            Pins.Refresh()
        end)
    end)
end

local Provider = CreateFromMixins(MapCanvasDataProviderMixin)

function Provider:RemoveAllData()
    self:GetMap():RemoveAllPinsByTemplate(TEMPLATE)
end

function Provider:RefreshAllData()
    self:RemoveAllData()
    local faction = ns.Learn.Active()
    local mapID = self:GetMap():GetMapID()
    local info = faction and mapID and C_Map.GetMapInfo(mapID)
    if not (info and info.mapType == Enum.UIMapType.Zone) then return end
    local showUnconfirmed = ns.settings.showUnconfirmed
    for _, node in ipairs(ns.data.nodes[faction]) do
        if node.confirmed or showUnconfirmed then
            local _, pos = C_Map.GetMapPosFromWorldPos(node.instance, CreateVector2D(node.px, node.py), mapID)
            local x, y
            if pos then x, y = pos:GetXY() end -- not "pos and pos:GetXY()": that keeps only x
            if x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
                self:GetMap():AcquirePin(TEMPLATE, node, faction):SetPosition(x, y)
            end
        end
    end
end

function Pins.Refresh()
    if Pins.provider and Pins.provider:GetMap() then Pins.provider:RefreshAllData() end
end

ns.On("PLAYER_LOGIN", function()
    if not WorldMapFrame then return end
    Pins.provider = Provider
    WorldMapFrame:AddDataProvider(Provider)
end)

ns.OnNodesChanged(Pins.Refresh)
