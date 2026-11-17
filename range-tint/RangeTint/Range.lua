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
local _, ns = ...
local Range = {}
ns.Range = Range

local INTERVAL = 0.2 -- seconds between checks while you have a target

local tinted = {} -- button -> true while its icon is tinted
local hooked = {} -- button -> true

-- Whether the action in this slot is out of range of your target.
function Range.OutOfRange(action)
    if not action or not HasAction(action) then return false end
    local inRange = C_ActionBar.IsActionInRange(action)
    if ns.IsSecret(inRange) then return false end
    return inRange == false
end

local function color()
    local r, g, b = ns.ParseColor(ns.settings.color)
    if not r then r, g, b = ns.ParseColor(ns.DEFAULTS.color) end
    return r, g, b
end

local function tint(button)
    tinted[button] = true
    button.icon:SetVertexColor(color())
end

local function untint(button)
    if not tinted[button] then return end
    tinted[button] = nil
    button:UpdateUsable()
end

local function wanted(button)
    return ns.settings and ns.settings.enabled and UnitExists("target") and button:IsVisible()
        and Range.OutOfRange(button.action)
end

local function hook(button)
    if hooked[button] or not button.UpdateUsable or not button.icon then return end
    hooked[button] = true
    hooksecurefunc(button, "UpdateUsable", function(self)
        if wanted(self) then tint(self) else tinted[self] = nil end
    end)
end

function Range.Buttons()
    local list = {}
    local frames = ActionBarButtonEventsFrame and ActionBarButtonEventsFrame.frames
    if frames then
        for _, button in pairs(frames) do list[#list + 1] = button end
    end
    return list
end

function Range.Update()
    for _, button in ipairs(Range.Buttons()) do
        hook(button)
        if hooked[button] then
            if wanted(button) then tint(button) else untint(button) end
        end
    end
end

-- Untint everything, e.g. when turned off.
function Range.Clear()
    for button in pairs(tinted) do untint(button) end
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
function Range.Refresh()
    local active = ns.settings and ns.settings.enabled and UnitExists("target")
    ticker:SetShown(active and true or false)
    Range.Update()
end

ns.On("PLAYER_LOGIN", Range.Refresh)
for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD", "ACTIONBAR_SLOT_CHANGED",
    "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR" }) do
    ns.On(event, Range.Refresh)
end
