-- Keeps a modified key from also triggering what the plain key does. With the wheel on
-- Shift+Mouse5 and the ping on Mouse5, pressing Shift+Mouse5 also started a ping. So
-- while the wheel's modifiers are held, the plain key (Mouse5) is bound to the wheel
-- too, through a secure state driver so that it works in combat.
local _, ns = ...
local KeyGuard = {}
ns.KeyGuard = KeyGuard

local ACTION = "EMOTEWHEEL_OPEN"
local MODIFIERS = { "ALT", "CTRL", "SHIFT", "META" }
local MODIFIER_SET = { ALT = true, CTRL = true, SHIFT = true, META = true }

local handler, active -- active: "<base>|<condition>" now driven, nil if none

-- "SHIFT-BUTTON5" -> "BUTTON5", "[mod:shift,nomod:alt,nomod:ctrl] on; off"; nil for a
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

local function apply()
    if InCombatLockdown() then return end -- redone on leaving combat
    local key = modifiedKey()
    local base, condition
    if key then base, condition = KeyGuard.Split(key) end
    local want = base and (base .. "|" .. condition)
    if want == active then return end
    active = want
    UnregisterStateDriver(handler, "guard")
    ClearOverrideBindings(handler)
    if base then
        handler:SetAttribute("base", base)
        RegisterStateDriver(handler, "guard", condition)
    end
end

function KeyGuard.Init()
    handler = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    handler:SetAttribute("action", ACTION)
    handler:SetAttribute("_onstate-guard", [[
        if newstate == "on" then
            self:SetBinding(true, self:GetAttribute("base"), self:GetAttribute("action"))
        else
            self:ClearBindings()
        end
    ]])
    apply()
end

ns.On("PLAYER_LOGIN", function() KeyGuard.Init() end)
ns.On("UPDATE_BINDINGS", function() if handler then apply() end end)
ns.On("PLAYER_REGEN_ENABLED", function() if handler then apply() end end)
