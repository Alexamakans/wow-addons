-- Hides world map quest markers for quests you don't track.
--
-- The markers are pins from the map's quest data provider (QuestPinTemplate):
-- the numbered markers, "?" turn-ins and the waypoint marker. The provider
-- rebuilds every pin in RefreshAllData (on map change, quest log and watch list
-- changes, super-tracking changes), so a post-hook on it hides the pins for
-- untracked quests each time. Blizzard's code runs untouched, so nothing is tainted.
--
-- Shown: quests on the watch list (the objective tracker), the super-tracked
-- quest, and the quest focused in the map's quest log (clicking it there).
-- The shaded objective areas (quest blobs) only ever show for the super-tracked,
-- focused or hovered quest, so they need no filtering.
--
-- The toggle is a checkbox at the bottom of the map's filter menu (the
-- dropdown at the top right of the map).
local _, ns = ...
local Map = {}
ns.Map = Map

local PIN_TEMPLATE = "QuestPinTemplate"
local LABEL = "Only tracked quests"
local TOOLTIP = "Show quest markers only for the quests you track, the one you're "
    .. "following and the one selected in the quest log. (TrackedQuestMap)"

function Map.IsTracked(questID)
    if not questID then return false end
    if C_QuestLog.GetQuestWatchType(questID) ~= nil then return true end
    if questID == C_SuperTrack.GetSuperTrackedQuestID() then return true end
    return QuestMapFrame_GetFocusedQuestID ~= nil and QuestMapFrame_GetFocusedQuestID() == questID
end

-- Shows or hides the map's current quest pins. With the filter off every pin
-- shows, as the map acquired them.
function Map.Apply()
    if not WorldMapFrame then return end
    local filter = ns.settings and ns.settings.enabled
    for pin in WorldMapFrame:EnumeratePinsByTemplate(PIN_TEMPLATE) do
        pin:SetShown(not filter or Map.IsTracked(pin:GetQuestID()))
    end
end

function Map.SetEnabled(on)
    ns.settings.enabled = on
    Map.Apply()
    if Map.checkbox then Map.checkbox:SetChecked(on) end
end

-- What Install found and what the menu hook did, for /tqm debug.
Map.debug = { hooked = 0, menuCalls = 0 }

local function buildMenuToggle(root)
    root:CreateDivider()
    local checkbox = root:CreateCheckbox(LABEL,
        function() return ns.settings.enabled end,
        function() Map.SetEnabled(not ns.settings.enabled) end)
    checkbox:SetOnEnter(function(button)
        GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
        GameTooltip_SetTitle(GameTooltip, LABEL)
        GameTooltip_AddNormalLine(GameTooltip, TOOLTIP)
        GameTooltip:Show()
    end)
    checkbox:SetOnLeave(function() GameTooltip:Hide() end)
end

local function addMenuToggle()
    Map.debug.toggle = "menu"
    Map.debug.handle = Menu.ModifyMenu("MENU_WORLD_MAP_TRACKING", function(_, root)
        Map.debug.menuCalls = Map.debug.menuCalls + 1
        local ok, err = pcall(buildMenuToggle, root)
        if not ok and Map.debug.menuError == nil then
            Map.debug.menuError = tostring(err)
            ns.Print("couldn't add the toggle to the map's filter menu: " .. tostring(err))
        end
    end)
end

-- Without the map's filter menu (some game modes turn it off), a checkbox on
-- the map's top right corner does the same.
local function addCheckbox()
    local cb = CreateFrame("CheckButton", nil, WorldMapFrame:GetCanvasContainer(), "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPRIGHT", -6, -6)
    cb:SetFrameStrata("HIGH")
    cb.Text:SetText(LABEL)
    cb.Text:ClearAllPoints()
    cb.Text:SetPoint("RIGHT", cb, "LEFT", -2, 0)
    cb:SetChecked(ns.settings.enabled)
    cb:SetScript("OnClick", function(self) Map.SetEnabled(self:GetChecked()) end)
    cb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip_SetTitle(GameTooltip, LABEL)
        GameTooltip_AddNormalLine(GameTooltip, TOOLTIP)
        GameTooltip:Show()
    end)
    cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    Map.checkbox = cb
    Map.debug.toggle = "checkbox"
end

-- The map's quest provider is a copy of QuestDataProviderMixin, so it carries
-- the mixin's own RefreshAllData; that identifies it without calling anything
-- on the other providers.
local function isQuestProvider(provider)
    return type(provider) == "table" and provider.RefreshAllData == QuestDataProviderMixin.RefreshAllData
end

function Map.Install()
    Map.debug.installed = true
    local hooked, providers = 0, 0
    for provider in pairs(WorldMapFrame.dataProviders) do
        providers = providers + 1
        if isQuestProvider(provider) then
            hooksecurefunc(provider, "RefreshAllData", Map.Apply)
            hooked = hooked + 1
        end
    end
    Map.debug.hooked, Map.debug.providers = hooked, providers
    if hooked == 0 then
        ns.Print("couldn't find the world map's quest markers; this client draws them differently.")
        return
    end
    Map.debug.filterButton = WorldMapFrame.WorldMapTrackingOptionsButton ~= nil
    if WorldMapFrame.WorldMapTrackingOptionsButton then addMenuToggle() else addCheckbox() end
    Map.Apply()
end

-- Errors here would otherwise be hidden (Lua errors are off by default), so
-- they're printed and kept for /tqm debug.
local function install()
    local ok, err = pcall(Map.Install)
    if not ok then
        Map.debug.installError = tostring(err)
        ns.Print("couldn't hook the world map: " .. tostring(err))
    end
end

ns.OnLoaded(function()
    EventUtil.ContinueOnAddOnLoaded("Blizzard_WorldMap", install)
end)
