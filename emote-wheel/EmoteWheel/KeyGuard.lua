-- Sharing a key with what the plain key does. With the wheel on Shift+Mouse5 and the
-- ping on Mouse5, Shift+Mouse5 does both: on every mouse press the game checks whether
-- the button is the ping's saved key, ignoring modifiers (GameEvent.HandleGlobalMouseEvent).
-- That same check is what pings on a unit frame, where a click never reaches the key
-- bindings, so the ping's saved binding has to stay.
--
-- The fix (Fix, on the user's click) "guards" the plain key instead: while exactly the
-- modifiers of a wheel key on it are held (any wheel: Shift+Mouse5 for one, Ctrl+Mouse5
-- for another), out of combat, its binding is lifted for the moment, and put back as
-- soon as they're released. The lift is never saved, and it's undone on
-- entering combat (bindings can't change in combat; there Shift+Mouse5 pings too, as
-- without EmoteWheel), on logout, and at login if a crash or something else saving the
-- bindings left it behind. Undo stops guarding.
local _, ns = ...
local KeyGuard = {}
ns.KeyGuard = KeyGuard

local MODIFIER_SET = { ALT = true, CTRL = true, SHIFT = true, META = true }
local MOUSE_BUTTONS = { BUTTON1 = "LeftButton", BUTTON2 = "RightButton", BUTTON3 = "MiddleButton" }

local watcher  -- shown while lifted; its OnUpdate puts the binding back once the modifiers are up
local repaired -- the login repair has run

-- "SHIFT-BUTTON5" -> "BUTTON5", { SHIFT = true }; nil for a key without modifiers.
function KeyGuard.Split(key)
    if type(key) ~= "string" then return nil end
    local held, base = {}, key
    while true do
        local mod, rest = base:match("^(%u+)%-(.+)$")
        if not (mod and MODIFIER_SET[mod]) then break end
        held[mod] = true
        base = rest
    end
    if base == key then return nil end
    return base, held
end

-- Whether exactly these modifiers are held. Meta only counts when it's one of them.
function KeyGuard.ModifiersHeld(held)
    if not IsAltKeyDown() ~= not held.ALT then return false end
    if not IsControlKeyDown() ~= not held.CTRL then return false end
    if not IsShiftKeyDown() ~= not held.SHIFT then return false end
    if held.META and not (IsMetaKeyDown and IsMetaKeyDown()) then return false end
    return true
end

-- Whether a key ("BUTTON5", "SHIFT-F") is held, modifiers aside; nil if that can't be told.
function KeyGuard.KeyDown(key)
    if type(key) ~= "string" then return nil end
    key = KeyGuard.Split(key) or key
    local n = key:match("^BUTTON(%d+)$")
    local button = MOUSE_BUTTONS[key] or (n and "Button" .. n)
    if button then return IsMouseButtonDown(button) and true or false end
    if IsKeyDown then return IsKeyDown(key) and true or false end
end

-- The keys bound to wheel n, in order.
function KeyGuard.Keys(n)
    local action = ns.WHEEL_ACTIONS[n]
    if not action then return {} end
    return { GetBindingKey(action) }
end

-- The key wheel n is opened with: of those whose modifiers are exactly held (a key
-- without any when none are), the first that is down, else the first of them; else its
-- first key; nil if it has none.
function KeyGuard.OpeningKey(n)
    local keys = KeyGuard.Keys(n)
    local match
    for _, key in ipairs(keys) do
        local _, held = KeyGuard.Split(key)
        if KeyGuard.ModifiersHeld(held or {}) then
            if KeyGuard.KeyDown(key) == true then return key end
            match = match or key
        end
    end
    return match or keys[1]
end

local function isWheelAction(action)
    for _, wheel in ipairs(ns.WHEEL_ACTIONS) do
        if action == wheel then return true end
    end
    return false
end

-- Wheel n's keys that have a modifier, as { base = "BUTTON5", held = { SHIFT = true } }.
local function modifiedKeys(n)
    local list = {}
    for _, key in ipairs(KeyGuard.Keys(n)) do
        local base, held = KeyGuard.Split(key)
        if base then list[#list + 1] = { base = base, held = held } end
    end
    return list
end

-- Every wheel key: the modified keys of every wheel.
local function wheelKeys()
    local list = {}
    for n = 1, #ns.WHEEL_ACTIONS do
        for _, k in ipairs(modifiedKeys(n)) do list[#list + 1] = k end
    end
    return list
end

local function guards()
    return ns.data and ns.data.guards or {}
end

-- The plain key's saved action, "" if none (overrides ignored). A lifted binding counts.
local function savedAction(key)
    local action = GetBindingAction(key, false) or ""
    local lifted = ns.data and ns.data.lifted
    if action == "" and lifted and lifted.key == key then return lifted.action end
    return action
end

-- Whether the plain key's saved action is the one guarded on it.
local function isGuarded(base)
    local action = guards()[base]
    return action ~= nil and action == savedAction(base)
end

-- The first action guarded on a plain key of wheel n's modified keys, and that key.
function KeyGuard.Guarded(n)
    for _, k in ipairs(modifiedKeys(n)) do
        if isGuarded(k.base) then return guards()[k.base], k.base end
    end
end

-- What a plain key's saved binding does when it clashes with a modified key of wheel n
-- and isn't guarded: the key, the binding name and its label ("BUTTON5",
-- "TOGGLEPINGLISTENER", "Ping"). The first such clash.
function KeyGuard.Conflict(n)
    for _, k in ipairs(modifiedKeys(n)) do
        local action = savedAction(k.base)
        if action ~= "" and not isWheelAction(action) and action ~= guards()[k.base] then
            return k.base, action, _G["BINDING_NAME_" .. action] or action
        end
    end
end

local function keyText(key)
    return GetBindingText and GetBindingText(key) or key
end
KeyGuard.KeyText = keyText

local function save()
    if SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end
end

-- Puts a lifted binding back. False in combat (it can't be lifted there: entering combat
-- puts it back).
local function putBack()
    local lifted = ns.data and ns.data.lifted
    if not lifted then return true end
    if InCombatLockdown() then return false end
    ns.data.lifted = nil
    if watcher then watcher:Hide() end
    if (GetBindingAction(lifted.key, false) or "") == "" then
        SetBinding(lifted.key, lifted.action)
        -- Something saved the bindings while it was lifted: save it back.
        if lifted.saved then save() end
    end
    return true
end

-- Whether no wheel key on the lifted plain key has its modifiers exactly held (so going
-- from Shift to Ctrl with wheels on Shift+Mouse5 and Ctrl+Mouse5 keeps it lifted).
local function modifiersUp()
    local lifted = ns.data and ns.data.lifted
    for _, k in ipairs(wheelKeys()) do
        if lifted and k.base == lifted.key and KeyGuard.ModifiersHeld(k.held) then return false end
    end
    return true
end

-- Lifts a guarded binding if exactly the modifiers of a wheel key on it are held.
local function lift()
    if not ns.data or ns.data.lifted or InCombatLockdown() then return end
    local base
    for _, k in ipairs(wheelKeys()) do
        if isGuarded(k.base) and KeyGuard.ModifiersHeld(k.held) then base = k.base; break end
    end
    if not base then return end
    local action = guards()[base]
    -- Held already (a ping in progress) or unknown: its release must still find the binding.
    if KeyGuard.KeyDown(base) ~= false then return end
    -- Typing (Shift for capitals), or the key bindings window open.
    if GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() then return end
    if SettingsPanel and SettingsPanel:IsShown() then return end
    if not watcher then
        watcher = CreateFrame("Frame")
        watcher:Hide()
        watcher:SetScript("OnUpdate", function() if modifiersUp() then putBack() end end)
    end
    ns.data.lifted = { key = base, action = action }
    SetBinding(base)
    watcher:Show()
end

local function check()
    if ns.data and ns.data.lifted then
        if modifiersUp() then putBack() end
    else
        lift()
    end
end

-- Guards every plain key whose action clashes with wheel n. True (it only takes effect
-- out of combat).
function KeyGuard.Fix(n)
    while true do
        local base, action = KeyGuard.Conflict(n)
        if not base then break end
        ns.data.guards[base] = action
    end
    check()
    return true
end

-- Stops guarding wheel n's plain keys, except one another wheel's modified key is also on
-- (that one stays: shared is true). ok is false only if a binding is lifted in combat,
-- which entering combat prevents.
function KeyGuard.Undo(n)
    local ok, shared = true, false
    for _, k in ipairs(modifiedKeys(n)) do
        if guards()[k.base] ~= nil then
            local other = false
            for m = 1, #ns.WHEEL_ACTIONS do
                if m ~= n then
                    for _, o in ipairs(modifiedKeys(m)) do
                        if o.base == k.base then other = true end
                    end
                end
            end
            if other then
                shared = true
            else
                local lifted = ns.data.lifted
                if lifted and lifted.key == k.base and not putBack() then
                    ok = false
                else
                    ns.data.guards[k.base] = nil
                end
            end
        end
    end
    return ok, shared
end

-- Whether any wheel has a key: the bindings have loaded.
local function anyWheelBound()
    for _, action in ipairs(ns.WHEEL_ACTIONS) do
        if GetBindingKey(action) then return true end
    end
    return false
end

-- At login: puts back a binding a crash or a save left lifted, and turns the older Fix
-- (which removed the plain key's saved binding for good) into a guard. Waits for the
-- bindings to load, and for combat to end.
local function repair(force)
    if repaired or not ns.data or InCombatLockdown() then return end
    if not force and not anyWheelBound() then return end
    repaired = true
    local d, changed = ns.data, false
    for _, field in ipairs({ "moved", "lifted" }) do
        local entry = d[field]
        if entry then
            if (GetBindingAction(entry.key, false) or "") == "" then
                SetBinding(entry.key, entry.action)
                changed = true
            end
            if field == "moved" then
                d.guards = d.guards or {}
                d.guards[entry.key] = entry.action
            end
            d[field] = nil
        end
    end
    if changed then save() end
end

if hooksecurefunc and SaveBindings then
    hooksecurefunc("SaveBindings", function()
        local lifted = ns.data and ns.data.lifted
        if lifted then lifted.saved = true end
    end)
end

ns.On("PLAYER_LOGIN", function() repair() end)
ns.On("PLAYER_ENTERING_WORLD", function() repair(true) end)
ns.On("UPDATE_BINDINGS", function()
    repair()
    -- Rebinding the plain key by hand while lifted: the new binding wins.
    local lifted = ns.data and ns.data.lifted
    if lifted and (GetBindingAction(lifted.key, false) or "") ~= "" then
        ns.data.lifted = nil
        if watcher then watcher:Hide() end
    end
    if ns.Editor then ns.Editor:Refresh() end
end)
ns.On("MODIFIER_STATE_CHANGED", check)
-- PLAYER_REGEN_DISABLED comes just before the lockdown, while bindings can still change.
ns.On("PLAYER_REGEN_DISABLED", putBack)
ns.On("PLAYER_REGEN_ENABLED", function() repair(true); check() end)
ns.On("PLAYER_LOGOUT", putBack)
