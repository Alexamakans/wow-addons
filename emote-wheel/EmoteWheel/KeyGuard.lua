-- Sharing a key with what the plain key does. With the wheel on Shift+Mouse5 and the
-- ping on Mouse5, Shift+Mouse5 does both: on every mouse press the game checks whether
-- the button is the ping's saved key, ignoring modifiers (GameEvent.HandleGlobalMouseEvent).
-- That same check is what pings on a unit frame, where a click never reaches the key
-- bindings, so the ping's saved binding has to stay.
--
-- The fix (Fix, on the user's click) "guards" the plain key instead: while exactly the
-- wheel's modifiers are held, out of combat, its binding is lifted for the moment, and
-- put back as soon as they're released. The lift is never saved, and it's undone on
-- entering combat (bindings can't change in combat; there Shift+Mouse5 pings too, as
-- without EmoteWheel), on logout, and at login if a crash or something else saving the
-- bindings left it behind. Undo stops guarding.
local _, ns = ...
local KeyGuard = {}
ns.KeyGuard = KeyGuard

local ACTION = "EMOTEWHEEL_OPEN"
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

-- The first key bound to the wheel that has a modifier.
local function modifiedKey()
    for _, key in ipairs({ GetBindingKey(ACTION) }) do
        if KeyGuard.Split(key) then return key end
    end
end

-- The plain key the wheel's binding is built on (BUTTON5), nil if none.
function KeyGuard.BaseKey()
    local key = modifiedKey()
    return key and (KeyGuard.Split(key))
end

-- The plain key's saved action, "" if none (overrides ignored). A lifted binding counts.
local function savedAction(key)
    local action = GetBindingAction(key, false) or ""
    local lifted = ns.data and ns.data.lifted
    if action == "" and lifted and lifted.key == key then return lifted.action end
    return action
end

-- The action guarded on the wheel's plain key, if any.
function KeyGuard.Guarded()
    local guard = ns.data and ns.data.guard
    local base = KeyGuard.BaseKey()
    if guard and base == guard.key and savedAction(base) == guard.action then return guard.action end
end

-- What the plain key's saved binding does when it clashes with the wheel and isn't
-- guarded: the key, the binding name and its label ("BUTTON5", "TOGGLEPINGLISTENER", "Ping").
function KeyGuard.Conflict()
    local base = KeyGuard.BaseKey()
    if not base then return nil end
    local action = savedAction(base)
    if action == "" or action == ACTION or action == KeyGuard.Guarded() then return nil end
    return base, action, _G["BINDING_NAME_" .. action] or action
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

local function modifiersUp()
    local _, held = KeyGuard.Split(modifiedKey())
    return not (held and KeyGuard.ModifiersHeld(held))
end

-- Lifts the guarded binding if exactly the wheel's modifiers are held.
local function lift()
    if not ns.data or ns.data.lifted or InCombatLockdown() then return end
    local action = KeyGuard.Guarded()
    if not action then return end
    local base, held = KeyGuard.Split(modifiedKey())
    if not KeyGuard.ModifiersHeld(held) then return end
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

-- Guards the plain key's clashing action. True (it only takes effect out of combat).
function KeyGuard.Fix()
    local base, action = KeyGuard.Conflict()
    if base then ns.data.guard = { key = base, action = action } end
    check()
    return true
end

-- Stops guarding. False only if the binding is lifted in combat, which entering combat prevents.
function KeyGuard.Undo()
    if not putBack() then return false end
    ns.data.guard = nil
    return true
end

-- At login: puts back a binding a crash or a save left lifted, and turns the older Fix
-- (which removed the plain key's saved binding for good) into a guard. Waits for the
-- bindings to load, and for combat to end.
local function repair(force)
    if repaired or not ns.data or InCombatLockdown() then return end
    if not force and not GetBindingKey(ACTION) then return end
    repaired = true
    local d, changed = ns.data, false
    for _, field in ipairs({ "moved", "lifted" }) do
        local entry = d[field]
        if entry then
            if (GetBindingAction(entry.key, false) or "") == "" then
                SetBinding(entry.key, entry.action)
                changed = true
            end
            if field == "moved" then d.guard = { key = entry.key, action = entry.action } end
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
