-- Sharing a key with what the plain key does. With the wheel on Shift+Mouse5 and the
-- ping on Mouse5, Shift+Mouse5 does both: the game finds the ping by its saved binding
-- whatever modifiers are held (as it does for movement), so an override can't stop it.
--
-- The fix moves the plain key's action into EmoteWheel (Move, on the user's click):
-- its saved binding is removed, and a secure state driver binds the plain key to
-- that action while the wheel's modifiers are up and to the wheel while they're held.
-- Mouse5 still pings, Shift+Mouse5 only opens the wheel, in combat too.
-- Undo puts the saved binding back. Without EmoteWheel the plain key does nothing
-- until then, so the options say so.
local _, ns = ...
local KeyGuard = {}
ns.KeyGuard = KeyGuard

local ACTION = "EMOTEWHEEL_OPEN"
local MODIFIERS = { "ALT", "CTRL", "SHIFT", "META" }
local MODIFIER_SET = { ALT = true, CTRL = true, SHIFT = true, META = true }

local handler, active -- active: what the state driver is set up for, nil if nothing

-- "SHIFT-BUTTON5" -> "BUTTON5", "[nomod:alt,nomod:ctrl,mod:shift] on; off"; nil for a
-- key without modifiers.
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
    local parts = {}
    for _, mod in ipairs(MODIFIERS) do
        if mod ~= "META" or held.META then
            parts[#parts + 1] = (held[mod] and "mod:" or "nomod:") .. mod:lower()
        end
    end
    return base, "[" .. table.concat(parts, ",") .. "] on; off"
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

-- The plain key's saved action, "" if none (overrides ignored).
local function savedAction(key)
    return GetBindingAction(key, false) or ""
end

-- The action moved into EmoteWheel for the wheel's plain key, if any.
function KeyGuard.Moved()
    local moved = ns.data.moved
    local base = KeyGuard.BaseKey()
    if moved and base == moved.key then return moved.action end
end

-- What the plain key's saved binding does when it clashes with the wheel: the binding
-- name and its label ("TOGGLEPINGLISTENER", "Ping"). Nil without a clash.
function KeyGuard.Conflict()
    local base = KeyGuard.BaseKey()
    if not base then return nil end
    local action = savedAction(base)
    if action == "" or action == ACTION then return nil end
    return base, action, _G["BINDING_NAME_" .. action] or action
end

local function keyText(key)
    return GetBindingText and GetBindingText(key) or key
end
KeyGuard.KeyText = keyText

local function apply()
    if InCombatLockdown() then return end -- redone on leaving combat
    -- Rebinding the plain key by hand ends the move: the new binding wins.
    local moved = ns.data.moved
    if moved and savedAction(moved.key) ~= "" then ns.data.moved = nil end
    local key = modifiedKey()
    local base, condition
    if key then base, condition = KeyGuard.Split(key) end
    local plain = base and KeyGuard.Moved() or nil
    local want = base and (base .. "|" .. condition .. "|" .. (plain or ""))
    if want == active then return end
    active = want
    UnregisterStateDriver(handler, "guard")
    ClearOverrideBindings(handler)
    if base then
        handler:SetAttribute("base", base)
        handler:SetAttribute("plain", plain)
        RegisterStateDriver(handler, "guard", condition)
    end
end

local function save()
    if SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end
end

-- Moves the plain key's saved action into EmoteWheel. False in combat.
function KeyGuard.Move()
    if InCombatLockdown() then return false end
    local base, action = KeyGuard.Conflict()
    if not base then return true end
    ns.data.moved = { key = base, action = action }
    SetBinding(base)
    save()
    apply()
    return true
end

-- Gives the moved action its saved binding back. False in combat.
function KeyGuard.Undo()
    if InCombatLockdown() then return false end
    local moved = ns.data.moved
    if not moved then return true end
    ns.data.moved = nil
    if savedAction(moved.key) == "" then
        SetBinding(moved.key, moved.action)
        save()
    end
    apply()
    return true
end

function KeyGuard.Init()
    handler = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    handler:SetAttribute("action", ACTION)
    handler:SetAttribute("_onstate-guard", [[
        local base, plain = self:GetAttribute("base"), self:GetAttribute("plain")
        self:ClearBindings()
        if newstate == "on" then
            self:SetBinding(true, base, self:GetAttribute("action"))
        elseif plain then
            self:SetBinding(true, base, plain)
        end
    ]])
    apply()
end

ns.On("PLAYER_LOGIN", function() KeyGuard.Init() end)
ns.On("UPDATE_BINDINGS", function()
    if not handler then return end
    apply()
    if ns.Editor then ns.Editor:Refresh() end
end)
ns.On("PLAYER_REGEN_ENABLED", function() if handler then apply() end end)
