-- Optional minimap button that toggles the search window. Drag it around the minimap
-- edge; the angle is saved in settings. Refresh shows or hides it per showMinimap.
local _, ns = ...
local Minimap_ = {}
ns.Minimap = Minimap_

local SIZE, EDGE_OFFSET = 31, 10

local button

local function place()
    local angle = math.rad(ns.settings.minimapAngle)
    local radius = Minimap:GetWidth() / 2 + EDGE_OFFSET
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function onDragUpdate()
    local cx, cy = Minimap:GetCenter()
    local scale = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
    ns.settings.minimapAngle = math.deg(math.atan2(y / scale - cy, x / scale - cx)) % 360
    place()
end

local function create()
    button = CreateFrame("Button", "GlobalInventoryMinimapButton", Minimap)
    button:SetSize(SIZE, SIZE)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_10")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnClick", function() ns.Window:Toggle() end)
    button:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate", onDragUpdate)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("GlobalInventory")
        GameTooltip:AddLine("Click to open the search window. Drag to move.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function Minimap_:Refresh()
    if not ns.settings.showMinimap then
        if button then
            button:SetScript("OnUpdate", nil)
            button:Hide()
        end
        return
    end
    if not button then create() end
    place()
    button:Show()
end

ns.OnLoaded(function()
    Minimap_:Refresh()
end)
