-- Animated sparkles around a nameplate: gold stars circling the plate's
-- centre, each twinkling on its own beat. One frame, moved to whichever plate
-- needs it; Blizzard's plate itself is left as it is.
local _, ns = ...
local Sparkle = {}
ns.Sparkle = Sparkle

local STAR = "Interface\\Cooldown\\star4" -- Blizzard's cooldown "bling" star
local COUNT = 6
local RADIUS_X, RADIUS_Y = 30, 20 -- the ellipse the stars circle on
local SPIN = 0.9                  -- radians per second around the ellipse
local TWINKLE = 3.2               -- radians per second of each star's pulse
local MIN_SIZE, MAX_SIZE = 8, 20

local frame, stars, clock

local function onUpdate(_, elapsed)
    clock = clock + elapsed
    for i, star in ipairs(stars) do
        local angle = clock * SPIN + (i - 1) * 2 * math.pi / COUNT
        local pulse = 0.5 + 0.5 * math.sin(clock * TWINKLE + i * 1.7)
        star:ClearAllPoints()
        star:SetPoint("CENTER", frame, "CENTER", math.cos(angle) * RADIUS_X, math.sin(angle) * RADIUS_Y)
        local size = MIN_SIZE + (MAX_SIZE - MIN_SIZE) * pulse
        star:SetSize(size, size)
        star:SetAlpha(0.3 + 0.7 * pulse)
    end
end

local function build()
    frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(1, 1)
    frame:Hide()
    stars, clock = {}, 0
    for i = 1, COUNT do
        local star = frame:CreateTexture(nil, "OVERLAY")
        star:SetTexture(STAR)
        star:SetBlendMode("ADD")
        star:SetVertexColor(1, 0.85, 0.3)
        stars[i] = star
    end
    frame:SetScript("OnUpdate", onUpdate)
end

-- Sparkle around `plate` (a nameplate frame).
function Sparkle.Show(plate)
    if not frame then build() end
    if frame:GetParent() ~= plate then
        frame:SetParent(plate)
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", plate, "CENTER")
        frame:SetFrameStrata(plate:GetFrameStrata())
        frame:SetFrameLevel(plate:GetFrameLevel() + 20)
    end
    frame:Show()
end

function Sparkle.Hide()
    if frame then frame:Hide() end
end

function Sparkle.Shown()
    return frame ~= nil and frame:IsShown()
end
