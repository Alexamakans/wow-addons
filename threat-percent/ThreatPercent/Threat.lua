-- Your threat on each mob, as a percentage in a small badge next to its
-- nameplate's health bar: a dark plate with a threat-coloured border and number.
--
-- The same numbers as Blizzard's threat number on the target frame: your
-- threat as a percentage of whoever has aggro (100% = level with them; melee
-- pull aggro at 110%, ranged at 130%), or, while you're tanking, how far ahead
-- of second place you are (150% = 50% more threat than anyone else). Coloured
-- by threat status: grey, yellow, orange, red, the game's threat colours. A
-- tank who has lost aggro is shown orange, as Blizzard does.
--
-- The game can hide threat values from addons (secret values), for example in
-- combat. Text and colours still accept them, but an addon can't make
-- decisions on them, so then: the percentage is always your threat against
-- whoever has aggro (the tank sees 100%) and it shows even at 0%. The colour
-- comes from UnitThreatSituation, which the game hides separately; if that's
-- hidden too, the game picks red or grey/orange from the hidden "tanking" flag.
local _, ns = ...
local Threat = {}
ns.Threat = Threat

local badges = setmetatable({}, { __mode = "k" }) -- unit frame -> badge
local ORANGE = 2 -- threat status "tanking, but not the highest threat"

-- Badge look: a solid dark plate with a threat-coloured border and number.
local HEIGHT, MIN_WIDTH, FIXED_WIDTH, PADDING, BORDER = 16, 30, 38, 8, 1
local FONT_SIZE = 11

local function solid(badge, sublevel, inset)
    local tex = badge:CreateTexture(nil, "BACKGROUND", nil, sublevel)
    tex:SetColorTexture(1, 1, 1, 1)
    tex:SetPoint("TOPLEFT", inset, -inset)
    tex:SetPoint("BOTTOMRIGHT", -inset, inset)
    return tex
end

local function createBadge(frame)
    local badge = CreateFrame("Frame", nil, frame)
    badge:SetSize(MIN_WIDTH, HEIGHT)
    badge.border = solid(badge, 0, 0)          -- threat colour, shows as the edge
    badge.bg = solid(badge, 1, BORDER)         -- dark fill on top of it
    badge.bg:SetVertexColor(0.05, 0.05, 0.05, 0.9)
    badge.text = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local font = badge.text:GetFont()
    badge.text:SetFont(font, FONT_SIZE, "OUTLINE")
    badge.text:SetShadowOffset(0, 0)
    badge.text:SetPoint("CENTER", 0, 0)
    return badge
end

local function badgeFor(frame)
    local badge = badges[frame]
    if not badge then
        badge = createBadge(frame)
        badges[frame] = badge
    end
    badge:ClearAllPoints()
    local bar = frame.healthBar or frame
    if ns.settings.side == "RIGHT" then
        badge:SetPoint("LEFT", bar, "RIGHT", 3, 0)
    else
        badge:SetPoint("RIGHT", bar, "LEFT", -3, 0)
    end
    return badge
end

-- Fit the badge to its number; a hidden number can't be measured, so then it
-- gets a width that fits "999%".
local function fitWidth(badge, hidden)
    local width = not hidden and badge.text:GetUnboundedStringWidth()
    if not width or ns.IsSecret(width) then
        badge:SetWidth(FIXED_WIDTH)
    else
        badge:SetWidth(math.max(MIN_WIDTH, math.ceil(width) + PADDING))
    end
end

local function hide(frame)
    if badges[frame] then badges[frame]:Hide() end
end

local function isTankRole()
    return PlayerUtil and PlayerUtil.IsPlayerEffectivelyTank and PlayerUtil.IsPlayerEffectivelyTank() or false
end

-- Tank role, not tanking: shown orange, as Blizzard does.
local function tankRule(status, isTanking)
    if not isTanking and isTankRole() then return ORANGE end
    return status
end

-- What to show for a mob: percentage, threat status, whether you're tanking,
-- and whether the percentage is hidden. nil when you're not on its threat
-- list. A hidden percentage still shows (the game formats it); the status is
-- then read separately, since the game can hide the numbers but not the
-- status, and is nil if that's hidden too.
function Threat.Values(unit)
    local isTanking, status, _, rawPercentage = UnitDetailedThreatSituation("player", unit)
    if not ns.IsSecret(rawPercentage) and rawPercentage == nil then return nil end
    if ns.IsSecret(isTanking) or ns.IsSecret(status) or ns.IsSecret(rawPercentage) then
        local plain = UnitThreatSituation("player", unit)
        if ns.IsSecret(plain) or plain == nil then
            return rawPercentage, nil, isTanking, true
        end
        return rawPercentage, tankRule(plain, plain >= 2), plain >= 2, true
    end
    local display = rawPercentage
    if isTanking then
        local lead = UnitThreatPercentageOfLead("player", unit)
        if not ns.IsSecret(lead) and lead then display = lead end
    end
    if not ns.IsSecret(display) and (not display or display == 0) then return nil end
    return display, tankRule(status, isTanking), isTanking, false
end

-- Threat colour. With only a hidden "tanking" flag to go on, the game picks:
-- red when tanking, otherwise grey (orange for a tank).
local function color(status, isTanking)
    if status then return GetThreatStatusColor(status) end
    local notTanking = isTankRole() and ORANGE or 0
    return C_CurveUtil.EvaluateColorFromBoolean(isTanking,
        CreateColor(GetThreatStatusColor(3)), CreateColor(GetThreatStatusColor(notTanking))):GetRGB()
end

local function shouldShow(unit)
    if not ns.settings.enabled then return false end
    if ns.settings.onlyInGroup and not IsInGroup() then return false end
    local class = UnitClassification(unit)
    if not ns.IsSecret(class) and class == "minus" then return false end
    return true
end

function Threat.Update(frame)
    if not frame or frame:IsForbidden() or type(frame.unit) ~= "string" then return end
    local unit = frame.unit
    if not shouldShow(unit) then return hide(frame) end
    local display, status, isTanking, hidden = Threat.Values(unit)
    if not hidden and display == nil then return hide(frame) end

    local badge = badgeFor(frame)
    badge.text:SetFormattedText("%.0f%%", display)
    fitWidth(badge, hidden)
    local r, g, b = color(status, isTanking)
    badge.text:SetTextColor(r, g, b)
    badge.border:SetVertexColor(r, g, b, 1)
    badge:Show()
end

local function frameForUnit(unit)
    local plate = C_NamePlate.GetNamePlateForUnit(unit) -- nil for forbidden plates
    return plate and plate.UnitFrame
end

function Threat.UpdateAll()
    if not ns.settings then return end
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        if plate.UnitFrame then Threat.Update(plate.UnitFrame) end
    end
end

-- Blizzard attaches the unit frame to the plate on this same event; if that
-- hasn't happened yet, try again next frame.
local function onAdded(unit, retried)
    local frame = frameForUnit(unit)
    if frame and frame.unit == unit then
        Threat.Update(frame)
    elseif not retried then
        C_Timer.After(0, function() onAdded(unit, true) end)
    end
end

ns.On("NAME_PLATE_UNIT_ADDED", function(unit) onAdded(unit) end)
ns.On("NAME_PLATE_UNIT_REMOVED", function(unit)
    local frame = frameForUnit(unit)
    if frame then hide(frame) end
end)
for _, event in ipairs({ "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE",
    "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do
    ns.On(event, Threat.UpdateAll)
end
