-- The saved wheels. Up to MAX_WHEELS named wheels, each on its own key binding slot.
-- Account-wide (EmoteWheelData), or a separate set for this character (EmoteWheelCharData).
local _, ns = ...
local Data = {}
ns.Data = Data

local MAX_NAME = 24
local account, char

local function copy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = copy(v) end
    return c
end

local function slices(tokens)
    local out = {}
    for i, token in ipairs(tokens) do out[i] = { emote = token } end
    return out
end

-- Older saved data: one list of emotes, and one guarded key. Safe to run again.
function Data.Migrate(acc)
    if type(acc.wheels) ~= "table" then
        local tokens = type(acc.emotes) == "table" and acc.emotes or ns.DEFAULT_EMOTES
        acc.wheels = { { name = "Emotes", slices = slices(tokens) } }
    end
    acc.emotes = nil
    if type(acc.guards) ~= "table" then acc.guards = {} end
    if type(acc.guard) == "table" and acc.guard.key then acc.guards[acc.guard.key] = acc.guard.action end
    acc.guard = nil
end

function Data.Wheels()
    return char.own and char.wheels or account.wheels
end

function Data.Get(n) return Data.Wheels()[n] end

function Data.IsCharacterSpecific() return char.own == true end

function Data.UpdateBindingLabels()
    local wheels = Data.Wheels()
    for n, action in ipairs(ns.WHEEL_ACTIONS) do
        local wheel = wheels[n]
        _G["BINDING_NAME_" .. action] = wheel and ("Emote wheel: " .. wheel.name) or ("Emote wheel: (none) " .. n)
    end
end

function Data.Add()
    local wheels = Data.Wheels()
    for n = 1, ns.MAX_WHEELS do
        if not wheels[n] then
            wheels[n] = { name = "Wheel " .. n, slices = {} }
            Data.UpdateBindingLabels()
            return n
        end
    end
end

function Data.Rename(n, name)
    local wheel = Data.Get(n)
    name = type(name) == "string" and name:match("^%s*(.-)%s*$") or ""
    -- Letters, not bytes: count every byte that doesn't continue a UTF-8 character.
    if not wheel or name == "" or select(2, name:gsub("[^\128-\191]", "")) > MAX_NAME then return false end
    wheel.name = name
    Data.UpdateBindingLabels()
    return true
end

function Data.Delete(n)
    Data.Wheels()[n] = nil
    Data.UpdateBindingLabels()
end

function Data.SetCharacterSpecific(on)
    if on and not char.wheels then char.wheels = copy(account.wheels) end
    char.own = on and true or nil
    Data.UpdateBindingLabels()
end

function Data.Load(acc, ch)
    Data.Migrate(acc)
    account, char = acc, ch
    ns.data = acc
    Data.UpdateBindingLabels()
end

ns.OnLoaded(function()
    EmoteWheelData = EmoteWheelData or {}
    EmoteWheelCharData = EmoteWheelCharData or {}
    Data.Load(EmoteWheelData, EmoteWheelCharData)
end)
