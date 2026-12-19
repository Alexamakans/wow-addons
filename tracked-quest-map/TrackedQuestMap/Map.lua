-- World map quest markers: on the zoomed-out maps too, and optionally only for
-- the quests you track.
--
-- The markers are pins from the map's quest data provider (QuestPinTemplate):
-- the numbered markers, "?" turn-ins and the waypoint marker. The provider
-- rebuilds every pin in RefreshAllData (on map change, quest log and watch list
-- changes, super-tracking changes), so everything here runs in a post-hook on it.
-- Blizzard's own code runs untouched.
--
-- Zoomed out: Blizzard's provider skips quests on continent, world and cosmic
-- maps (MapUtil.ShouldMapTypeShowQuests), except the super-tracked one. On those
-- maps the hook asks every zone below the shown map for its quests
-- (C_QuestLog.GetQuestsOnMap), moves each position from
-- the zone onto the shown map (C_Map.GetMapRectOnMap) and adds the pin through
-- the provider's AddQuest, so it looks and behaves like Blizzard's (tooltip with
-- the objectives, click to follow). Close markers are spread out by a quantizer
-- of our own, as the provider does on zone maps.
--
-- Never GetQuestsOnMapCached, the provider's own cache: our call fills the
-- zone's cache entry, the entry is then tainted, and when Blizzard later draws
-- that zone it acquires its own quest pins tainted. Their SetPassThroughButtons
-- is then blocked in combat (seen 2026-12-18, hundreds of times per session).
--
-- Those pins come from a pool of our own: QuestPinTemplate plus
-- TrackedQuestMapPinTemplate (Pin.xml), whose mixin skips
-- CheckMouseButtonPassthrough. The map calls that on every pin it hands out, and
-- it calls SetPassThroughButtons, which is restricted: from an addon it's
-- blocked ("Interface action failed because of an AddOn", seen 2026-12-18). The
-- templates are combined when the pin is made, as QuestPinTemplate only exists
-- once the world map has loaded. Blizzard's own quest pins are never touched.
--
-- Only tracked quests: quests on the watch list (the objective tracker), the
-- super-tracked quest, and the quest focused in the map's quest log. Every other
-- quest's pins are hidden. The shaded objective areas (quest blobs) only ever
-- show for the super-tracked, focused or hovered quest, so they need no filtering.
--
-- The toggles are at the bottom of the map's filter menu (the dropdown at the
-- top right of the map).
local _, ns = ...
local Map = {}
ns.Map = Map

local PIN_TEMPLATE = "QuestPinTemplate"
local OUR_TEMPLATE = "QuestPinTemplate, TrackedQuestMapPinTemplate"

-- Global: Pin.xml names it. Applied after QuestPinMixin, so this one method wins.
TrackedQuestMapPinMixin = {}
function TrackedQuestMapPinMixin:CheckMouseButtonPassthrough() end

-- The provider, as AddQuest sees it, handing out our template instead.
local proxies = setmetatable({}, { __mode = "k" })
local function proxyOf(provider)
    local proxy = proxies[provider]
    if not proxy then
        proxy = setmetatable({ GetPinTemplate = function() return OUR_TEMPLATE end }, { __index = provider })
        proxies[provider] = proxy
    end
    return proxy
end
local LABEL = "Only tracked quests"
local TOOLTIP = "Show quest markers only for the quests you track, the one you're "
    .. "following and the one selected in the quest log. (QuestMap)"
local ZOOMED_LABEL = "Quests on zoomed-out maps"
local ZOOMED_TOOLTIP = "Show quest markers on the continent and world maps too, not "
    .. "only on zone maps. (QuestMap)"
local QUANTIZER_CELLS = 75 -- as Blizzard's quest provider
local SAME_SPOT = 0.002    -- one quest's markers closer than this (map widths) are one marker

function Map.IsTracked(questID)
    if not questID then return false end
    if C_QuestLog.GetQuestWatchType(questID) ~= nil then return true end
    if questID == C_SuperTrack.GetSuperTrackedQuestID() then return true end
    return QuestMapFrame_GetFocusedQuestID ~= nil and QuestMapFrame_GetFocusedQuestID() == questID
end

local function passesFilter(questID)
    return not ns.settings.enabled or Map.IsTracked(questID)
end

-- What Install found and what the hooks did, for /qm debug.
Map.debug = { hooked = 0, menuCalls = 0, zones = 0, added = 0 }

-- Zones below a map, each with where it sits on that map. A map's zones and
-- their places don't change, so this is kept per map.
local zoneCache = {}
function Map.ZonesOn(mapID)
    local zones = zoneCache[mapID]
    if zones then return zones end
    zones = {}
    for _, child in ipairs(C_Map.GetMapChildrenInfo(mapID, Enum.UIMapType.Zone, true) or {}) do
        local left, right, top, bottom = C_Map.GetMapRectOnMap(child.mapID, mapID)
        if left and right and top and bottom and right > left and bottom > top then
            zones[#zones + 1] = { mapID = child.mapID, left = left, right = right, top = top, bottom = bottom }
        end
    end
    zoneCache[mapID] = zones
    return zones
end

-- Whether a quest from a zone's list gets a marker on a zoomed-out map: the
-- same rules as Blizzard's provider on zone maps, then the tracked filter.
local function wanted(info, focused)
    local questID = info.questID
    if not questID or info.isMapIndicatorQuest then return false end
    if focused and focused ~= questID then return false end
    if QuestUtils_IsQuestWorldQuest and QuestUtils_IsQuestWorldQuest(questID) then return false end
    if QuestUtils_IsQuestBonusObjective and QuestUtils_IsQuestBonusObjective(questID) then return false end
    if not HaveQuestData(questID) then return false end
    return passesFilter(questID)
end

local quantizer
local function quantize(pins)
    if not WorldMapPOIQuantizerMixin then return end
    if not quantizer then
        quantizer = CreateFromMixins(WorldMapPOIQuantizerMixin)
        quantizer:OnLoad(QUANTIZER_CELLS, QUANTIZER_CELLS)
    end
    local w, h = WorldMapFrame:DenormalizeHorizontalSize(1), WorldMapFrame:DenormalizeVerticalSize(1)
    if w and h and h > 0 then quantizer:Resize(math.ceil(QUANTIZER_CELLS * w / h), QUANTIZER_CELLS) end
    quantizer:ClearAndQuantize(pins)
    for _, pin in ipairs(pins) do
        pin:SetPosition(pin.quantizedX or pin.normalizedX, pin.quantizedY or pin.normalizedY)
    end
end

-- Our pins on the shown map. The provider's RemoveAllData removes every quest
-- pin, ours included (it runs first in every refresh), so the list is emptied there.
local added = {}

function Map.OnRemoveAll()
    added = {}
    WorldMapFrame:RemoveAllPinsByTemplate(OUR_TEMPLATE)
end

local function removeAdded()
    for _, pin in ipairs(added) do WorldMapFrame:RemovePin(pin) end
    added = {}
end

-- Adds the zoomed-out markers. Assumes the previous ones are gone.
function Map.AddZoomedOut(provider)
    added = {}
    Map.debug.zones, Map.debug.added = 0, 0
    if not (ns.settings.zoomedOut and provider and GetCVarBool("questPOI")) then return end
    local mapID = WorldMapFrame:GetMapID()
    local mapInfo = mapID and C_Map.GetMapInfo(mapID)
    if not mapInfo or MapUtil.ShouldMapTypeShowQuests(mapInfo.mapType) then return end

    -- Quests Blizzard already pinned here (the super-tracked one) aren't added again.
    local placed = {}
    for pin in WorldMapFrame:EnumeratePinsByTemplate(PIN_TEMPLATE) do
        local questID = pin:GetQuestID()
        if questID then placed[questID] = true end
    end
    local spots = {} -- questID -> positions already added
    local focused = QuestMapFrame_GetFocusedQuestID and QuestMapFrame_GetFocusedQuestID()
    local zones = Map.ZonesOn(mapID)
    Map.debug.zones = #zones
    for _, zone in ipairs(zones) do
        for _, info in ipairs(C_QuestLog.GetQuestsOnMap(zone.mapID) or {}) do
            local questID = info.questID
            if not placed[questID] and info.x and info.y and wanted(info, focused) then
                local x = zone.left + info.x * (zone.right - zone.left)
                local y = zone.top + info.y * (zone.bottom - zone.top)
                local seen = spots[questID] or {}
                spots[questID] = seen
                local dup = false
                for _, s in ipairs(seen) do
                    if math.abs(s[1] - x) < SAME_SPOT and math.abs(s[2] - y) < SAME_SPOT then dup = true break end
                end
                if not dup then
                    seen[#seen + 1] = { x, y }
                    added[#added + 1] = provider.AddQuest(proxyOf(provider), questID, x, y, #added + 1)
                end
            end
        end
    end
    Map.debug.added = #added
    quantize(added)
end

-- Shows or hides the map's current quest pins. With the filter off every pin
-- shows, as the map acquired them.
function Map.Filter()
    if not WorldMapFrame then return end
    for _, template in ipairs({ PIN_TEMPLATE, OUR_TEMPLATE }) do
        for pin in WorldMapFrame:EnumeratePinsByTemplate(template) do
            pin:SetShown(passesFilter(pin:GetQuestID()))
        end
    end
end

-- The post-hook on the quest provider's RefreshAllData.
function Map.OnRefresh(provider)
    Map.AddZoomedOut(provider)
    Map.Filter()
end

-- After a setting changes: rebuild our pins on the shown map.
function Map.Refresh()
    if not WorldMapFrame then return end
    removeAdded()
    if Map.provider and WorldMapFrame:IsShown() then Map.AddZoomedOut(Map.provider) end
    Map.Filter()
end

function Map.SetEnabled(on)
    ns.settings.enabled = on
    Map.Refresh()
    if Map.checkbox then Map.checkbox:SetChecked(on) end
end

function Map.SetZoomedOut(on)
    ns.settings.zoomedOut = on
    Map.Refresh()
end

local function addCheck(root, label, tooltip, get, set)
    local checkbox = root:CreateCheckbox(label, get, function() set(not get()) end)
    checkbox:SetOnEnter(function(button)
        GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
        GameTooltip_SetTitle(GameTooltip, label)
        GameTooltip_AddNormalLine(GameTooltip, tooltip)
        GameTooltip:Show()
    end)
    checkbox:SetOnLeave(function() GameTooltip:Hide() end)
end

local function buildMenuToggles(root)
    root:CreateDivider()
    addCheck(root, ZOOMED_LABEL, ZOOMED_TOOLTIP,
        function() return ns.settings.zoomedOut end, Map.SetZoomedOut)
    addCheck(root, LABEL, TOOLTIP,
        function() return ns.settings.enabled end, Map.SetEnabled)
end

local function addMenuToggle()
    Map.debug.toggle = "menu"
    Map.debug.handle = Menu.ModifyMenu("MENU_WORLD_MAP_TRACKING", function(_, root)
        Map.debug.menuCalls = Map.debug.menuCalls + 1
        local ok, err = pcall(buildMenuToggles, root)
        if not ok and Map.debug.menuError == nil then
            Map.debug.menuError = tostring(err)
            ns.Print("couldn't add the toggles to the map's filter menu: " .. tostring(err))
        end
    end)
end

-- Without the map's filter menu (some game modes turn it off), a checkbox on
-- the map's top right corner toggles the tracked filter; the rest is in the options.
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

-- Errors in the hook would otherwise be hidden (Lua errors are off by default),
-- so the first one is printed and kept for /qm debug.
local function onRefresh(provider)
    local ok, err = pcall(Map.OnRefresh, provider)
    if not ok and Map.debug.refreshError == nil then
        Map.debug.refreshError = tostring(err)
        ns.Print("couldn't update the map's quest markers: " .. tostring(err))
    end
end

function Map.Install()
    Map.debug.installed = true
    local hooked, providers = 0, 0
    for provider in pairs(WorldMapFrame.dataProviders) do
        providers = providers + 1
        if isQuestProvider(provider) then
            hooksecurefunc(provider, "RemoveAllData", Map.OnRemoveAll)
            hooksecurefunc(provider, "RefreshAllData", onRefresh)
            Map.provider = provider
            hooked = hooked + 1
        end
    end
    Map.debug.hooked, Map.debug.providers = hooked, providers
    -- QuestPinTemplate is a Button; the map makes unknown templates as Frames.
    if hooked > 0 then WorldMapFrame:SetPinTemplateType(OUR_TEMPLATE, "Button") end
    if hooked == 0 then
        ns.Print("couldn't find the world map's quest markers; this client draws them differently.")
        return
    end
    Map.debug.filterButton = WorldMapFrame.WorldMapTrackingOptionsButton ~= nil
    if WorldMapFrame.WorldMapTrackingOptionsButton then addMenuToggle() else addCheckbox() end
    Map.Refresh()
end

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
