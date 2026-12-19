-- Records Lua errors, Lua warnings and blocked addon actions into ErrorLogData, which
-- the game writes to disk on /reload and logout (WTF/Account/<account>/SavedVariables/
-- ErrorLog.lua).
--
-- Lua errors and warnings: Blizzard's handler (Blizzard_ScriptErrors, loaded for every
-- game type) passes each error to ScriptErrorsFrame:DisplayMessageInternal(message,
-- messageType, stack, locals), and LUA_WARNING goes there too; that runs whether or not
-- the error popup is turned on. A post-hook there sees every one without replacing the
-- game's error handler. Errors from before this addon loaded are already in
-- ScriptErrorsFrame.errorData and are taken from there once.
--
-- Blocked actions: ADDON_ACTION_BLOCKED ("Interface action failed because of an AddOn")
-- and ADDON_ACTION_FORBIDDEN (the "disable this addon?" popup) give (addon, function);
-- MACRO_ACTION_BLOCKED / _FORBIDDEN give (function).
--
-- Taint log: the events don't say why the call was tainted. The game writes that to
-- Logs/taint.log while the taintLog CVar is on (default 0; SetCVar from an addon works,
-- verified 2026-12-19). Addons can't read that file, so this only keeps it on.
local _, ns = ...
ns.COLOR = "ff5555"

ns.DEFAULTS = {
    windowPoint = "CENTER",
    windowX = 0,
    windowY = 0,
    windowWidth = 640,
    windowHeight = 480,
    taintLog = true,
}

local MAX_ENTRIES = 500 -- oldest (by last seen) dropped beyond this
local MAX_TEXT = 8000   -- longest stack or locals kept

local Log = {}
ns.Log = Log
Log.changed = {} -- functions run after anything is recorded

local function clean(s)
    if s == nil then return nil end
    if ns.IsSecret(s) then return "<secret>" end
    s = tostring(s)
    if #s > MAX_TEXT then s = s:sub(1, MAX_TEXT) .. "\n<cut>" end
    return s
end

-- The entry list, kept in ErrorLogData (account-wide): newest last.
function Log.Entries()
    ErrorLogData = type(ErrorLogData) == "table" and ErrorLogData or {}
    ErrorLogData.entries = ErrorLogData.entries or {}
    return ErrorLogData.entries
end

local function character()
    local name = ns.PlayerFullName and ns.PlayerFullName()
    if ns.IsSecret(name) then return nil end
    return name
end

local function build()
    local _, b = GetBuildInfo()
    return b
end

-- Adds an entry, or counts one more of an identical entry (same kind, message, stack).
function Log.Record(kind, message, stack, locals, addon)
    message, stack, locals = clean(message) or "?", clean(stack), clean(locals)
    local entries = Log.Entries()
    local now = time()
    for i = #entries, 1, -1 do
        local e = entries[i]
        if e.kind == kind and e.message == message and e.stack == stack then
            e.count = (e.count or 1) + 1
            e.last = now
            e.locals = locals or e.locals
            -- move it to the end so the list stays ordered by last seen
            table.remove(entries, i)
            entries[#entries + 1] = e
            for _, fn in ipairs(Log.changed) do fn() end
            return e
        end
    end
    local e = {
        kind = kind, message = message, stack = stack, locals = locals, addon = addon,
        count = 1, first = now, last = now, character = character(), build = build(),
    }
    entries[#entries + 1] = e
    while #entries > MAX_ENTRIES do table.remove(entries, 1) end
    for _, fn in ipairs(Log.changed) do fn() end
    return e
end

function Log.Clear()
    wipe(Log.Entries())
    for _, fn in ipairs(Log.changed) do fn() end
end

-- ScriptErrorsFrame's message types (Blizzard_ScriptErrorsFrame.lua).
local ERROR_TYPE, WARNING_TYPE = 0, 1
local function kindOf(messageType)
    return messageType == WARNING_TYPE and "warning" or "error"
end

local hooked = false
local function hookErrors()
    local f = ScriptErrorsFrame
    if hooked or type(f) ~= "table" or type(f.DisplayMessageInternal) ~= "function" then return end
    hooked = true
    -- Errors from before this addon loaded. Their text is already escaped by Blizzard.
    local data = f.errorData
    if type(data) == "table" then
        for i = 1, #data do
            local d = data[i]
            if type(d) ~= "table" or type(d.message) ~= "string" then break end
            local e = Log.Record(kindOf(d.messageType), d.message, d.stack, d.locals)
            if type(d.count) == "number" and d.count > 1 then e.count = e.count + d.count - 1 end
        end
    end
    hooksecurefunc(f, "DisplayMessageInternal", function(_, message, messageType, stack, locals)
        -- pcall: an error here would come straight back to this hook.
        pcall(Log.Record, kindOf(messageType), message, stack, locals)
    end)
end

-- The game names the function with its brackets ("Frame:SetPassThroughButtons()").
local function funcName(func)
    if func == nil or ns.IsSecret(func) then return "?" end
    func = tostring(func)
    return func:find("%)$") and func or func .. "()"
end

-- Blocked actions also note whether it happened in combat.
local function recordBlocked(kind, text, addon)
    local e = Log.Record(kind, text, nil, nil, addon)
    local combat = InCombatLockdown() and true or false
    if e.count == 1 then e.combat = combat elseif e.combat ~= combat then e.combat = "both" end
end

local function blocked(kind)
    return function(addon, func)
        if ns.IsSecret(addon) then addon = nil end
        local text = ("%s tried to call the protected function %s"):format(
            addon and ('AddOn "' .. tostring(addon) .. '"') or "An AddOn", funcName(func))
        recordBlocked(kind, text, addon and tostring(addon) or nil)
    end
end
local function macroBlocked(kind)
    return function(func)
        recordBlocked(kind, ("A macro tried to call the protected function %s"):format(funcName(func)))
    end
end

ns.On("ADDON_ACTION_BLOCKED", blocked("blocked"))
ns.On("ADDON_ACTION_FORBIDDEN", blocked("forbidden"))
ns.On("MACRO_ACTION_BLOCKED", macroBlocked("macro blocked"))
ns.On("MACRO_ACTION_FORBIDDEN", macroBlocked("macro forbidden"))

-- Level 1 logs blocked actions with their taint source; a level set by hand stays.
function ns.ApplyTaintLog()
    if ns.settings.taintLog then
        if (tonumber(GetCVar("taintLog")) or 0) < 1 then SetCVar("taintLog", "1") end
    else
        SetCVar("taintLog", "0")
    end
end

ns.OnLoaded(function()
    Log.Entries()
    if ns.settings.taintLog then ns.ApplyTaintLog() end
    hookErrors()
end)
-- In case Blizzard's error frame wasn't there yet when this addon loaded.
ns.On("PLAYER_LOGIN", hookErrors)
