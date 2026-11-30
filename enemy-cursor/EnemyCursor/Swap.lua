-- The decision: while the mouse is over an enemy-faction player, set the chosen
-- cursor; on leaving, give the cursor back to the game once. Tick runs from every hook
-- in Hooks.lua. The game re-picks its own world cursor every frame, so this can only
-- win most frames, not all of them.
local _, ns = ...
local Swap = {}
ns.Swap = Swap

local active = false -- we've set the cursor and not reset it since
local busy = false   -- inside SetCursorByMode, which may fire CURSOR_CHANGED at once

function Swap.IsEnemy(unit)
    if not UnitIsPlayer(unit) then return false end
    local theirs, mine = UnitFactionGroup(unit), UnitFactionGroup("player")
    if theirs == nil or mine == nil or ns.IsSecret(theirs) or ns.IsSecret(mine) then return false end
    return theirs ~= mine
end

-- The game function that sets the chosen cursor and its argument, or nil when it
-- can't be set (a saved key the game or this version doesn't know, an empty custom
-- path). Runs every frame, so it makes no closures.
local function setter(key)
    local c = ns.CURSOR_BY_KEY[key]
    if not c then return nil end
    if c.mode then
        local m = Enum and Enum.Cursormode and Enum.Cursormode[c.mode]
        if m then return SetCursorByMode, m end
        return nil
    end
    local path = c.path or ns.CustomPath()
    if path then return SetCursor, path end
    return nil
end

-- A targeting spell or something held on the cursor (item, spell, money) has its own
-- cursor the player needs to see; ours never replaces it.
local function cursorBusy()
    return SpellIsTargeting() or GetCursorInfo() ~= nil
end

-- Whether the hovered unit is beyond the cantRange distance, so the "can't" version
-- shows. Only checked out of combat (modern clients restrict this check against
-- hostile units in combat); a missing or failing check counts as in range.
local function outOfRange()
    local index = ns.settings.cantRange
    if not index or index == 0 or type(CheckInteractDistance) ~= "function" then return false end
    if InCombatLockdown() then return false end
    local ok, inRange = pcall(CheckInteractDistance, "mouseover", index)
    return ok and inRange == false
end

-- The key of the cursor to show now: the chosen one, or its "can't" version.
local function currentKey()
    local key = ns.settings.cursor
    local cantKey = ns.CANT[key]
    if cantKey and ns.Available(ns.CURSOR_BY_KEY[cantKey]) and outOfRange() then return cantKey end
    return key
end

-- Whether the hovered unit gets our cursor: an enemy-faction player, or any unit at
-- all while the anyUnit testing setting is on.
local function wanted()
    if ns.settings.anyUnit then return UnitExists("mouseover") end
    return Swap.IsEnemy("mouseover")
end

-- A click drops mouseover: the game clears it while a mouse button is down, and brings
-- it back only once the mouse moves (in game, 2026-11-30). So after a click on the
-- unit, ours is kept, with the cursor last shown, until the mouse moves.
local clicked = false   -- a button went down while ours was shown, mouse not moved since
local lastX, lastY, lastKey

local function buttonDown()
    return IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")
end

local function mouseStill()
    local x, y = GetCursorPosition()
    return x == lastX and y == lastY
end

-- The key of the cursor to show now, or nil for the game's own.
local function showKey()
    local s = ns.settings
    if not s.enabled or cursorBusy() then return nil end
    if wanted() then
        clicked = false
        lastX, lastY = GetCursorPosition()
        lastKey = currentKey()
        return lastKey
    end
    if active and (buttonDown() or clicked) and mouseStill() then
        clicked = true
        return lastKey
    end
    return nil
end

-- source: the settings key of the hook calling, e.g. "hookOnUpdate".
function Swap.Tick(source)
    if busy or not ns.settings then return end
    local s = ns.settings
    local key = showKey()
    if key then
        local set, arg = setter(key)
        if set and s[source] then
            busy = true
            set(arg)
            busy = false
            active = true
        end
    elseif active then
        active = false
        clicked = false
        ResetCursor()
    end
end

-- After a settings change: drops our cursor if it shouldn't be shown any more.
function Swap.Refresh()
    if active and not (ns.settings.enabled and setter(ns.settings.cursor) and wanted()) then
        active = false
        clicked = false
        ResetCursor()
    end
end

-- With the hardware cursor (the graphics driver draws it, outside the game's frames)
-- the game's own world cursor wins some frames and ours flickers. With HardwareCursor 0
-- the game draws the cursor itself and ours holds (seen in game, 2026-11-30). Applied
-- when the option changes, and at login while it's on; turning the option off puts the
-- hardware cursor back. A client without the setting is left alone.
function Swap.ApplyCursorDrawing()
    if GetCVar("HardwareCursor") == nil then return end
    SetCVar("HardwareCursor", ns.settings.noFlicker and "0" or "1")
end

ns.OnLoaded(function()
    if ns.settings.noFlicker then Swap.ApplyCursorDrawing() end
end)
