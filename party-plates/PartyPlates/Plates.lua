-- Styles the nameplates of party (and raid) members: a bright border around
-- the health bar, a larger plate, and optionally class-coloured health.
--
-- Size: the unit frame normally fills its plate (SetAllPoints), so scaling it
-- would keep the width and only grow the height. Styled frames are instead
-- anchored at the plate's bottom with the plate's size, then scaled, so they
-- grow evenly in both directions, upwards from the plate's bottom edge.
--
-- Nameplates inside instances are "forbidden" frames that addons can't touch;
-- they come with their own FORBIDDEN_NAME_PLATE_* events, which this ignores,
-- so nothing changes there. Unit identity can also be a secret value when the
-- game restricts it; such plates are left as they are.
--
-- On top: a group member's unit frame moves one frame strata above the highest
-- strata any plate is in (the game may put enemy plates higher than friendly
-- ones). Strata are drawn in order, so it draws above every other plate, and
-- the game keeps managing frame levels inside the strata (the unit frame uses
-- its plate's level), so group members keep their usual order among themselves.
--
-- Unit frames are pooled and reused for other units, so every style is undone
-- when a plate goes to someone who isn't in the group.
local _, ns = ...
local Plates = {}
ns.Plates = Plates

local styled = setmetatable({}, { __mode = "k" }) -- unit frame -> { border, color = {r,g,b} }

-- Whether a nameplate unit is someone in your group (not you). false when it
-- can't be told.
function Plates.IsGroupMember(unit)
    if not unit then return false end
    local isPlayer = UnitIsUnit(unit, "player")
    if ns.IsSecret(isPlayer) or isPlayer then return false end
    local party, raid = UnitInParty(unit), UnitInRaid(unit)
    if ns.IsSecret(party) or ns.IsSecret(raid) then return false end
    return party == true or raid ~= nil
end

local function classColor(unit)
    local _, class = UnitClass(unit)
    if not class or ns.IsSecret(class) then return nil end
    return RAID_CLASS_COLORS[class]
end

local Kit = ns.PlateKit
Plates.Above = Kit.Above

local function isStyled(frame) return styled[frame] ~= nil end

-- Class colour over whatever Blizzard picked; Blizzard's colour is kept to put
-- back when the plate stops being styled.
local function applyColor(frame, state)
    local color = ns.settings.classColors and classColor(frame.unit)
    if color then
        if not state.color then
            local r, g, b = frame.healthBar:GetStatusBarColor()
            state.color = { r, g, b }
        end
        frame.healthBar:SetStatusBarColor(color.r, color.g, color.b)
    elseif state.color then
        frame.healthBar:SetStatusBarColor(unpack(state.color))
        state.color = nil
    end
end

local function unstyle(frame)
    local state = styled[frame]
    if not state then return end
    if state.border then state.border:Hide() end
    if state.color then frame.healthBar:SetStatusBarColor(unpack(state.color)) end
    Kit.Restore(frame)
    styled[frame] = nil
end

-- Styles or unstyles one nameplate unit frame for its current unit.
function Plates.Update(frame)
    if not Kit.IsUnitFrame(frame) then return end
    if not Plates.IsGroupMember(frame.unit) then
        unstyle(frame)
        return
    end
    local state = styled[frame] or {}
    styled[frame] = state
    if ns.settings.border then
        state.border = state.border or Kit.Border(frame.healthBar, ns.BORDER_SIZE)
        local r, g, b = ns.BorderColor()
        state.border:SetBackdropBorderColor(r, g, b, 1)
        state.border:Show()
    elseif state.border then
        state.border:Hide()
    end
    Kit.Fit(frame, ns.settings.scale)
    if ns.settings.onTop then
        Kit.Raise(frame, isStyled)
    else
        frame:SetFrameStrata(frame:GetParent():GetFrameStrata())
    end
    applyColor(frame, state)
end

function Plates.UpdateAll()
    if not ns.settings then return end
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        if plate.UnitFrame then Plates.Update(plate.UnitFrame) end
    end
end

-- Blizzard attaches the unit frame to the plate on this same event; if that
-- hasn't happened yet, try again next frame.
local function onAdded(unit, retried)
    local frame = Kit.FrameForUnit(unit)
    if frame and frame.unit == unit then
        Plates.UpdateAll() -- a new plate may be in a higher strata than the rest
    elseif not retried then
        C_Timer.After(0, function() onAdded(unit, true) end)
    end
end
ns.On("NAME_PLATE_UNIT_ADDED", function(unit) onAdded(unit) end)
-- For /pplates debug: each plate's unit, whether it's styled, and its layering.
function Plates.Describe()
    local lines = {}
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        local f = plate.UnitFrame
        if f then
            lines[#lines + 1] = ("%s%s: plate %s/%d, frame %s/%d, scale %.2f"):format(
                tostring(f.unit), styled[f] and " (party)" or "",
                plate:GetFrameStrata(), plate:GetFrameLevel(), f:GetFrameStrata(), f:GetFrameLevel(), f:GetScale())
        end
    end
    return lines
end

ns.On("NAME_PLATE_UNIT_REMOVED", function(unit)
    local frame = Kit.FrameForUnit(unit)
    if frame then unstyle(frame) end
end)
ns.On("GROUP_ROSTER_UPDATE", Plates.UpdateAll)
ns.On("PLAYER_ENTERING_WORLD", Plates.UpdateAll)

-- Blizzard recolours health bars (target changes, threat, reconnects); put the
-- class colour back each time it does.
hooksecurefunc("CompactUnitFrame_UpdateHealthColor", function(frame)
    local state = styled[frame]
    if not state or not ns.settings.classColors or not Kit.IsUnitFrame(frame) then return end
    state.color = nil -- Blizzard's new colour is the one to restore later
    applyColor(frame, state)
end)
