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

local function mode()
    local m = Enum and Enum.Cursormode and Enum.Cursormode[ns.settings.cursor]
    return m
end

-- A targeting spell or something held on the cursor (item, spell, money) has its own
-- cursor the player needs to see; ours never replaces it.
local function cursorBusy()
    return SpellIsTargeting() or GetCursorInfo() ~= nil
end

-- Whether the hovered unit gets our cursor: an enemy-faction player, or any unit at
-- all while the anyUnit testing setting is on.
local function wanted()
    if ns.settings.anyUnit then return UnitExists("mouseover") end
    return Swap.IsEnemy("mouseover")
end

-- source: the settings key of the hook calling, e.g. "hookOnUpdate".
function Swap.Tick(source)
    if busy or not ns.settings then return end
    local s = ns.settings
    if s.enabled and not cursorBusy() and wanted() then
        local m = mode()
        if m and s[source] then
            busy = true
            SetCursorByMode(m)
            busy = false
            active = true
        end
    elseif active then
        active = false
        ResetCursor()
    end
end

-- After a settings change: drops our cursor if it shouldn't be shown any more.
function Swap.Refresh()
    if active and not (ns.settings.enabled and mode() and wanted()) then
        active = false
        ResetCursor()
    end
end
