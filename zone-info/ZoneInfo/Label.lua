-- The zone name at the top of the world map, shown while hovering a zone:
-- coloured by faction and followed by the zone's level range.
--
-- Blizzard's area label (AreaLabelFrameMixin) would add the range itself from
-- C_Map.GetMapLevels, but Forever has no level data for it. While hovering, the
-- label re-sets the plain zone name every frame, then calls EvaluateLabels to
-- draw it. ZoneInfo post-hooks EvaluateLabels and rewrites the drawn text when
-- it is a known zone's plain name, so Blizzard's own label data is never
-- changed and turning ZoneInfo off needs no undo.
local _, ns = ...
local Label = {}
ns.Label = Label

local COLOR_KEYS = { H = "hordeColor", A = "allianceColor", C = "contestedColor" }

local byName -- zone name, in the game's language -> uiMapID

local function zoneByName(name)
    if not byName then
        byName = {}
        for mapID, zone in pairs(ns.Zones) do
            local info = C_Map.GetMapInfo(mapID)
            local known = info and info.name and byName[info.name]
            -- Two maps may share a name (Zephras Isle); prefer one with levels.
            if info and info.name and (not known or (not ns.Zones[known].min and zone.min)) then
                byName[info.name] = mapID
            end
        end
    end
    return byName[name]
end

local function colorCode(f)
    local key = COLOR_KEYS[f]
    local r, g, b = ns.ParseColor(ns.settings[key])
    if not r then r, g, b = ns.ParseColor(ns.DEFAULTS[key]) end
    return ("|cff%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- The label text for a zone: its name in its faction's colour, then its level range.
function Label.Text(mapID, name)
    local zone = ns.Zones[mapID]
    local text = colorCode(zone.f) .. name .. "|r"
    if ns.settings.showLevels and zone.min then
        text = text .. " " .. AREA_NAME_FONT_COLOR:WrapTextInColorCode(("(%d - %d)"):format(zone.min, zone.max))
    end
    return text
end

-- Runs after every EvaluateLabels: decorates the shown text if it's a zone's
-- plain name in the area-name label.
function Label.Apply(label)
    if not (ns.settings and ns.settings.enabled) then return end
    local info = label:GetHighestPriorityLabelInfo()
    if not info or info ~= label.labelInfoByType[MAP_AREA_LABEL_TYPE.AREA_NAME] then return end
    local name = label.Name:GetText()
    if not name or name ~= info.name then return end
    local mapID = zoneByName(name)
    if not mapID then return end
    label.Name:SetText(Label.Text(mapID, name))
    -- The label tints its whole text; white lets the colour codes show as they are.
    label.Name:SetVertexColor(1, 1, 1)
end

local function isAreaLabelProvider(provider)
    return type(provider) == "table" and provider.Label ~= nil
        and provider.OnSetAreaLabel == AreaLabelDataProviderMixin.OnSetAreaLabel
end

function Label.Install()
    for provider in pairs(WorldMapFrame.dataProviders) do
        if isAreaLabelProvider(provider) then
            hooksecurefunc(provider.Label, "EvaluateLabels", Label.Apply)
            return
        end
    end
    ns.Print("couldn't find the world map's zone label; this client draws it differently.")
end

ns.OnLoaded(function()
    EventUtil.ContinueOnAddOnLoaded("Blizzard_WorldMap", function()
        local ok, err = pcall(Label.Install)
        if not ok then ns.Print("couldn't hook the world map: " .. tostring(err)) end
    end)
end)
