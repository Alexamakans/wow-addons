-- The countdown bar shown while flying: the destination and the time left, or how long
-- the flight has taken so far ("timing…") when part of the trip was never timed.
-- Drag it to move it; the position is saved.
local _, ns = ...
local Bar = {}
ns.Bar = Bar

local frame, name
local WIDTH, PAD = 220, 16 -- the bar's least width; room either side of the text

-- Sets the text and widens the bar to fit it (never narrower than WIDTH).
local function setText(text)
    frame.Text:SetText(text)
    -- In steps of 20, so the bar doesn't twitch as the digits change width.
    local w = math.ceil((frame.Text:GetStringWidth() + 2 * PAD) / 20) * 20
    frame:SetWidth(math.max(WIDTH, w))
end

local function create()
    local s = ns.settings
    frame = CreateFrame("StatusBar", "FlightETABar", UIParent)
    frame:SetSize(WIDTH, 18)
    frame:SetPoint(s.barPoint, UIParent, s.barPoint, s.barX, s.barY)
    frame:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    frame:SetStatusBarColor(0.2, 0.6, 1)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        s.barPoint, s.barX, s.barY = point, x, y
    end)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.6)
    frame.Text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.Text:SetPoint("CENTER")
    frame:Hide()
end

function Bar:Show(destination)
    name = destination or "Flight"
    if not ns.settings.showBar then return end
    if not frame then create() end
    frame:Show()
end

-- remaining: seconds left, or nil when the trip isn't fully timed; elapsed: seconds
-- since take-off; estimated: the time left uses converted or reverse timings.
function Bar:Set(remaining, elapsed, estimated)
    if not (frame and frame:IsShown()) then return end
    local T = ns.Timings
    if remaining then
        frame:SetMinMaxValues(0, math.max(elapsed + math.max(remaining, 0), 1))
        frame:SetValue(elapsed)
        setText(("%s  %s%s"):format(name, estimated and "~" or "", T.FormatTime(remaining)))
    else
        frame:SetMinMaxValues(0, 1)
        frame:SetValue(0)
        setText(("%s  timing… %s"):format(name, T.FormatTime(elapsed)))
    end
end

function Bar:Hide()
    if frame then frame:Hide() end
end

-- Back to the default position (the options' Reset button).
function Bar:ResetPosition()
    local s, d = ns.settings, ns.DEFAULTS
    s.barPoint, s.barX, s.barY = d.barPoint, d.barX, d.barY
    if frame then
        frame:ClearAllPoints()
        frame:SetPoint(s.barPoint, UIParent, s.barPoint, s.barX, s.barY)
    end
end
