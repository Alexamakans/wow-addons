-- Tints an action button's icon while its action can't reach your target.
--
-- The game's own range indicator only turns the keybind text red. RangeTint
-- asks C_ActionBar.IsActionInRange for each shown button a few times a second
-- while you have a target: false means out of range, nil means the action has
-- no range (or there's nothing to check against), and only false is tinted.
--
-- The game sets the icon's colour itself in UpdateUsable (white, blue when out
-- of mana, grey when unusable), so RangeTint hooks it and puts the tint back
-- afterwards. To remove a tint it calls UpdateUsable, which restores the
-- game's colour.
--
-- The red keybind comes from ACTION_RANGE_CHECK_UPDATE, which the game sends
-- for each slot a shown button range-checks. IsActionInRange can lag it by
-- seconds, so RangeTint keeps the event's answer per slot and prefers it, and
-- re-checks that slot's buttons at once instead of waiting for the next poll.
-- When a button stops showing a slot, Blizzard turns its range check off and
-- no more events come, so the saved answer is dropped then.
--
-- Bartender4's buttons (LibActionButton-1.0) have no UpdateUsable method, so
-- RangeTint hooks the icon's SetVertexColor instead, asks button:IsInRange(),
-- and untints with UpdateAction(true), which repaints the icon.
local _, ns = ...
local Range = {}
ns.Range = Range

local INTERVAL = 0.2 -- seconds between checks while you have a target

local tinted = {} -- button -> true while its icon is tinted
local hooked = {} -- button -> true
local slotRange = {} -- slot -> true/false from ACTION_RANGE_CHECK_UPDATE

-- Whether the action in this slot is out of range of your target.
function Range.OutOfRange(action)
    if not action or not HasAction(action) then return false end
    if slotRange[action] ~= nil then return not slotRange[action] end
    local inRange = C_ActionBar.IsActionInRange(action)
    if ns.IsSecret(inRange) then return false end
    return inRange == false
end

local function color()
    local r, g, b = ns.ParseColor(ns.settings.color)
    if not r then r, g, b = ns.ParseColor(ns.DEFAULTS.color) end
    return r, g, b
end

local painting = false -- true while RangeTint sets an icon's colour

local function tint(button)
    tinted[button] = true
    painting = true
    button.icon:SetVertexColor(color())
    painting = false
end

local function untint(button)
    if not tinted[button] then return end
    tinted[button] = nil
    if button.UpdateUsable then button:UpdateUsable() else button:UpdateAction(true) end
end

local function outOfRange(button)
    if not button.IsInRange or (button.action or 0) ~= 0 then return Range.OutOfRange(button.action) end
    local inRange = button:IsInRange()
    return not ns.IsSecret(inRange) and inRange == false
end

local function wanted(button)
    return ns.settings and ns.settings.enabled and UnitExists("target") and button:IsVisible()
        and outOfRange(button)
end

local function hook(button)
    if hooked[button] or not button.icon then return end
    if button.UpdateUsable then
        hooksecurefunc(button, "UpdateUsable", function(self)
            if wanted(self) then tint(self) else tinted[self] = nil end
        end)
    elseif button.UpdateAction and button.IsInRange then
        hooksecurefunc(button.icon, "SetVertexColor", function()
            if tinted[button] and not painting then tint(button) end
        end)
    else
        return
    end
    hooked[button] = true
end

local function check(button)
    hook(button)
    if hooked[button] then
        if wanted(button) then tint(button) else untint(button) end
    end
end

-- Every Blizzard action bar button registers with ActionBarButtonEventsFrame,
-- every LibActionButton-1.0 button (Bartender4) in the library's buttonRegistry.
function Range.Update()
    local frames = ActionBarButtonEventsFrame and ActionBarButtonEventsFrame.frames
    for _, button in pairs(frames or {}) do check(button) end
    local lab = LibStub and LibStub("LibActionButton-1.0", true)
    for button in pairs(lab and lab.buttonRegistry or {}) do check(button) end
end

local elapsed = 0
local ticker = CreateFrame("Frame")
ticker:Hide()
ticker:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < INTERVAL then return end
    elapsed = 0
    Range.Update()
end)

-- Checks run only while there's a target: without one nothing is out of range.
-- Also applies a changed setting: turned off untints, a new colour re-tints.
function Range.Refresh()
    ticker:SetShown(ns.settings and ns.settings.enabled and UnitExists("target") or false)
    Range.Update()
end

-- The buttons showing a slot are in ActionBarButtonRangeCheckFrame.actions.
local rangeFrame = ActionBarButtonRangeCheckFrame
ns.On("ACTION_RANGE_CHECK_UPDATE", function(slot, inRange, checksRange)
    if ns.IsSecret(slot) or ns.IsSecret(inRange) or ns.IsSecret(checksRange) then return end
    if checksRange then slotRange[slot] = inRange and true or false else slotRange[slot] = nil end
    for button in pairs(rangeFrame and rangeFrame.actions and rangeFrame.actions[slot] or {}) do
        check(button)
    end
end)
if rangeFrame and rangeFrame.UnregisterFrame then
    hooksecurefunc(rangeFrame, "UnregisterFrame", function(_, action) slotRange[action] = nil end)
end
ns.On("ACTIONBAR_SLOT_CHANGED", function(slot)
    if slot == 0 then slotRange = {} elseif slot then slotRange[slot] = nil end
end)
ns.On("PLAYER_LOGIN", Range.Refresh)
for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD", "ACTIONBAR_SLOT_CHANGED",
    "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR" }) do
    ns.On(event, Range.Refresh)
end
