-- Rotates the tracking spells (Find Herbs, Find Minerals, Find Treasure).
--
-- C_Minimap.SetTracking is not a protected function in this client's API
-- documentation, so switching starts on a timer. Every switch is checked a
-- second later; if the game keeps refusing (or reports ADDON_ACTION_BLOCKED),
-- switching falls back to "on a key press while moving", which runs inside a
-- hardware event. All switching happens out of combat only.
--
-- Tracking types that turn out to stay on together (found at runtime: after a
-- switch the previous one is still active) are kept on permanently instead
-- of being rotated.
local ADDON, ns = ...
local Tracking = {}
ns.Tracking = Tracking

local VERIFY_DELAY = 1
local MAX_FAILS = 3

local method = "timer"   -- "timer" | "key" | "off"   (resets each session)
local lastSwitch = 0
local fails = 0
local attempt            -- { kind, before = { kind = true }, done }
local looting = false
local coexists = {}      -- coexists[a][b] = true: a and b stay on together
local announced = {}

local SETTING = { herb = "trackHerbs", ore = "trackOre", treasure = "trackTreasure" }

-- Tracking entries this character has: kind -> { index, active, name, texture }.
function Tracking:Scan()
    local out = {}
    local names = {}
    for kind, id in pairs(ns.TRACK_SPELL) do
        local name = C_Spell.GetSpellName(id)
        if name then names[name] = kind end
    end
    for i = 1, C_Minimap.GetNumTrackingTypes() do
        local info = C_Minimap.GetTrackingInfo(i)
        if info then
            local kind
            for k, id in pairs(ns.TRACK_SPELL) do
                if info.spellID == id then kind = k end
            end
            kind = kind or names[info.name]
            if kind then
                out[kind] = { index = i, active = info.active, name = info.name, texture = info.texture }
            end
        end
    end
    return out
end

local function persistent(kind, wanted)
    for _, other in ipairs(wanted) do
        if other ~= kind and not (coexists[kind] and coexists[kind][other]) then return false end
    end
    return #wanted > 1
end

-- wanted: kinds that are enabled and known. rotation: those that must take
-- turns. keep: those that stay on alongside the rotation.
function Tracking:Plan(scan)
    local wanted, rotation, keep = {}, {}, {}
    for _, kind in ipairs(ns.TYPES) do
        if scan[kind] and ns.settings[SETTING[kind]] then wanted[#wanted + 1] = kind end
    end
    for _, kind in ipairs(wanted) do
        if persistent(kind, wanted) then keep[#keep + 1] = kind else rotation[#rotation + 1] = kind end
    end
    return wanted, rotation, keep
end

local function isCasting()
    local casting = UnitCastingInfo("player")
    local channel = UnitChannelInfo("player")
    if ns.IsSecret(casting) or ns.IsSecret(channel) then return true end
    return casting ~= nil or channel ~= nil
end

local function onCooldown(kind)
    local cd = C_Spell.GetSpellCooldown(ns.TRACK_SPELL[kind])
    return cd ~= nil and cd.isActive
end

-- Why a switch can't happen right now, or nil.
function Tracking:Blocker()
    if not ns.settings.switching then return "switching is off" end
    if method == "off" then return "the game refuses tracking switches" end
    if InCombatLockdown() or UnitAffectingCombat("player") then return "in combat" end
    if UnitIsDeadOrGhost("player") then return "dead" end
    if UnitOnTaxi("player") then return "on a flight path" end
    if looting then return "looting" end
    if isCasting() then return "casting" end
    return nil
end

local function setTracking(kind, scan, source)
    attempt = { kind = kind, before = {}, source = source }
    for k, e in pairs(scan) do
        if e.active then attempt.before[k] = true end
    end
    C_Minimap.SetTracking(scan[kind].index, true)
    lastSwitch = GetTime()
    C_Timer.After(VERIFY_DELAY, function() Tracking:Verify() end)
end

local function escalate(reason)
    if method == "timer" then
        method = "key"
        ns.Print("the game won't switch tracking on a timer (" .. reason .. "). "
            .. "Switching on key presses while you move instead.")
        Tracking:SetUpKeys()
    elseif method == "key" then
        method = "off"
        ns.Print("the game refused tracking switches on key presses too (" .. reason .. "). Switching stopped.")
    end
    fails = 0
end

function Tracking:Verify()
    local a = attempt
    if not a or a.done then return end
    a.done = true
    local scan = self:Scan()
    local target = scan[a.kind]
    if target and target.active then
        fails = 0
        -- Anything that was on before and still is coexists with the target.
        for k in pairs(a.before) do
            if k ~= a.kind and scan[k] and scan[k].active then
                coexists[k] = coexists[k] or {}
                coexists[a.kind] = coexists[a.kind] or {}
                coexists[k][a.kind], coexists[a.kind][k] = true, true
                local key = k < a.kind and (k .. "+" .. a.kind) or (a.kind .. "+" .. k)
                if not announced[key] then
                    announced[key] = true
                    ns.Print(("%s and %s stay on together; no need to switch between them."):format(
                        scan[k].name, target.name))
                end
            end
        end
        return
    end
    -- Not on. Ignore it when something else explains it.
    if self:Blocker() or onCooldown(a.kind) then return end
    fails = fails + 1
    ns.Debug(("switch to %s didn't take (%d/%d)"):format(a.kind, fails, MAX_FAILS))
    if fails >= MAX_FAILS then escalate("switch didn't take " .. MAX_FAILS .. " times") end
end

-- One step: keep the persistent ones on, then advance the rotation if due.
function Tracking:Step(source)
    if attempt and not attempt.done then return end
    if self:Blocker() then return end
    local scan = self:Scan()
    local _, rotation, keep = self:Plan(scan)

    for _, kind in ipairs(keep) do
        if not scan[kind].active and not onCooldown(kind) then
            setTracking(kind, scan, source)
            return
        end
    end

    if #rotation == 0 then return end
    local current
    for i, kind in ipairs(rotation) do
        if scan[kind].active then current = i end
    end
    if current and #rotation == 1 then return end
    if current and GetTime() - lastSwitch < ns.settings.interval then return end

    local nextKind = rotation[current and (current % #rotation) + 1 or 1]
    if onCooldown(nextKind) then return end
    setTracking(nextKind, scan, source)
end

-- Key press fallback ---------------------------------------------------------

local keyFrame
local keysReady = false

local function onKeyDown()
    if method ~= "key" or not IsPlayerMoving() then return end
    Tracking:Step("key")
end

-- The frame must pass every key on to the game. Propagation is switched on
-- and confirmed before the frame starts listening, so a refusal can never
-- swallow the keyboard. These calls are restricted in combat.
function Tracking:SetUpKeys()
    if keysReady or method ~= "key" or InCombatLockdown() then return end
    keyFrame = keyFrame or CreateFrame("Frame", nil, UIParent)
    pcall(keyFrame.SetPropagateKeyboardInput, keyFrame, true)
    if not keyFrame:GetPropagateKeyboardInput() then
        ns.Print("couldn't listen for key presses safely; switching stopped.")
        method = "off"
        return
    end
    keyFrame:SetScript("OnKeyDown", onKeyDown)
    pcall(keyFrame.EnableKeyboard, keyFrame, true)
    keysReady = true
end

-- Status ----------------------------------------------------------------------

function Tracking:Method()
    return method
end

function Tracking:Status()
    local scan = self:Scan()
    local wanted, rotation, keep = self:Plan(scan)
    local function names(list)
        local t = {}
        for _, k in ipairs(list) do t[#t + 1] = scan[k].name end
        return #t > 0 and table.concat(t, ", ") or "none"
    end
    local how = ({
        timer = "every " .. ns.settings.interval .. "s" .. (ns.settings.onlyWhileMoving and " while moving" or ""),
        key = "on key presses while moving, every " .. ns.settings.interval .. "s at most",
        off = "|cffff5050refused by the game|r",
    })[method]
    return ("rotating: %s; kept on: %s; %s%s"):format(names(rotation), names(keep), how,
        self:Blocker() and (" (paused: " .. self:Blocker() .. ")") or "")
end

-- Events ------------------------------------------------------------------------

function Tracking:Tick()
    if method == "timer" and (not ns.settings.onlyWhileMoving or IsPlayerMoving()) then
        self:Step("timer")
    end
end

ns.On("PLAYER_LOGIN", function()
    lastSwitch = GetTime()
    C_Timer.NewTicker(0.25, function() Tracking:Tick() end)
end)

ns.On("PLAYER_REGEN_ENABLED", function() Tracking:SetUpKeys() end)
ns.On("LOOT_OPENED", function() looting = true end)
ns.On("LOOT_CLOSED", function() looting = false end)

local function onRefused(addon, func)
    if addon == ADDON and attempt and not attempt.done then
        attempt.done = true
        escalate("blocked: " .. tostring(func))
    end
end
ns.On("ADDON_ACTION_BLOCKED", onRefused)
ns.On("ADDON_ACTION_FORBIDDEN", onRefused)

-- Test hook (tests/run.lua): start in a given mode.
function Tracking._ForceMethodForTest(m)
    method = m
    Tracking:SetUpKeys()
end
