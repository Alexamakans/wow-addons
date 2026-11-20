-- Styles the nameplates of listed players: a red border around the health bar,
-- an optional pulsing glow, and a larger plate drawn above the others.
--
-- Unit frames are pooled and reused for other units, so every style is undone
-- when a plate goes to someone who isn't listed. Forbidden plates (instances)
-- are left alone; secret names leave a plate as it is.
local _, ns = ...
local Plates = {}
ns.KosPlates = Plates

local Kit = ns.PlateKit
local BORDER_SIZE = 3
local GLOW_SIZE = 7
local WHITE = "Interface\\Buttons\\WHITE8X8" -- already used for PlateKit.Border

local styled = setmetatable({}, { __mode = "k" }) -- unit frame -> true while styled
-- unit frame -> { border, glow }: frames are never freed, so they are made once
-- per pooled unit frame and reused.
local widgets = setmetatable({}, { __mode = "k" })

local function isStyled(frame) return styled[frame] ~= nil end

-- A pulsing slab behind the health bar that shows GLOW_SIZE past its edge.
local function makeGlow(bar)
    local glow = CreateFrame("Frame", nil, bar)
    glow:SetPoint("TOPLEFT", -GLOW_SIZE, GLOW_SIZE)
    glow:SetPoint("BOTTOMRIGHT", GLOW_SIZE, -GLOW_SIZE)
    glow:SetFrameLevel(math.max(0, bar:GetFrameLevel() - 1))
    glow.tex = glow:CreateTexture(nil, "BACKGROUND")
    glow.tex:SetAllPoints(glow)
    glow.tex:SetTexture(WHITE)
    local group = glow:CreateAnimationGroup()
    group:SetLooping("BOUNCE")
    local alpha = group:CreateAnimation("Alpha")
    alpha:SetFromAlpha(0.3)
    alpha:SetToAlpha(1)
    alpha:SetDuration(0.6)
    glow.group = group
    return glow
end

local function unstyle(frame)
    if not styled[frame] then return end
    local state = widgets[frame]
    if state.border then state.border:Hide() end
    if state.glow then
        state.glow.group:Stop()
        state.glow:Hide()
    end
    Kit.Restore(frame)
    styled[frame] = nil
end

local function style(frame)
    local state = widgets[frame] or {}
    widgets[frame] = state
    styled[frame] = true
    local r, g, b = ns.ParseColor(ns.settings.borderColor)
    r, g, b = r or 1, g or 0.125, b or 0.125
    state.border = state.border or Kit.Border(frame.healthBar, BORDER_SIZE)
    state.border:SetBackdropBorderColor(r, g, b, 1)
    state.border:Show()
    if ns.settings.glow then
        state.glow = state.glow or makeGlow(frame.healthBar)
        state.glow.tex:SetVertexColor(r, g, b, 1)
        state.glow:Show()
        if not state.glow.group:IsPlaying() then state.glow.group:Play() end
    elseif state.glow then
        state.glow.group:Stop()
        state.glow:Hide()
    end
    Kit.Fit(frame, ns.settings.scale)
    Kit.Raise(frame, isStyled)
end

-- Whether a unit is a listed player (secret or unknown names are not).
function Plates.IsListed(unit)
    local isPlayer = UnitIsPlayer(unit)
    if ns.IsSecret(isPlayer) or not isPlayer then return false end
    local name = ns.UnitFullName(unit)
    return name ~= nil and ns.Store:Match(name) ~= nil
end

function Plates.Style(frame) style(frame) end
function Plates.Unstyle(frame) unstyle(frame) end

-- Styles or unstyles one nameplate unit frame for its current unit.
function Plates.Update(frame)
    if not Kit.IsUnitFrame(frame) then return end
    if Plates.IsListed(frame.unit) then style(frame) else unstyle(frame) end
end

function Plates.UpdateAll()
    if not ns.settings then return end
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        if plate.UnitFrame then Plates.Update(plate.UnitFrame) end
    end
end

-- Re-checks the plate showing `unit` (a nameplate unit, or target/mouseover
-- when they have one). Blizzard attaches the unit frame to the plate on the
-- same event that adds it; if that hasn't happened yet (the pooled frame still
-- shows its previous unit), try again next frame.
function Plates.UpdateUnit(unit, retried)
    local frame = Kit.FrameForUnit(unit)
    local isPlate = unit:find("^nameplate") ~= nil
    local ready = frame and type(frame.unit) == "string" and frame.unit:find("^nameplate")
        and (frame.unit == unit or not isPlate)
    if ready then
        Plates.Update(frame)
    elseif not retried and isPlate then
        C_Timer.After(0, function() Plates.UpdateUnit(unit, true) end)
    end
end

ns.On("NAME_PLATE_UNIT_REMOVED", function(unit)
    local frame = Kit.FrameForUnit(unit)
    if frame then unstyle(frame) end
end)
ns.On("PLAYER_ENTERING_WORLD", Plates.UpdateAll)
