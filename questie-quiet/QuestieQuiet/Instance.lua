-- Chat bubbles inside dungeons and raids are forbidden frames: no addon can hide one
-- of them. With the option on, party and raid chat bubbles are turned off there and
-- turned back on when you leave. Only settings that were on are touched, and which
-- ones were turned off is kept in QuestieQuietState, so a /reload, logout or crash
-- inside still turns them back on later.
local _, ns = ...

local CVARS = { "chatBubblesParty", "chatBubblesRaid" }

-- Whether party and raid bubbles should be off, given IsInInstance()'s instance type.
function ns.InstanceBubblesOff(settings, instanceType)
    return settings.enabled and settings.instanceBubbles
        and (instanceType == "party" or instanceType == "raid") or false
end

function ns.ApplyInstanceBubbles()
    if not (ns.settings and ns.state) then return end
    local _, instanceType = IsInInstance()
    if ns.IsSecret(instanceType) then return end
    local off = ns.InstanceBubblesOff(ns.settings, instanceType)
    local turnedOff = ns.state.turnedOff
    for _, name in ipairs(CVARS) do
        if off then
            if not turnedOff[name] and C_CVar.GetCVarBool(name) then
                SetCVar(name, "0")
                turnedOff[name] = true
            end
        elseif turnedOff[name] then
            SetCVar(name, "1")
            turnedOff[name] = nil
        end
    end
end

ns.OnLoaded(function()
    QuestieQuietState = QuestieQuietState or {}
    QuestieQuietState.turnedOff = QuestieQuietState.turnedOff or {}
    ns.state = QuestieQuietState
end)

ns.On("PLAYER_ENTERING_WORLD", ns.ApplyInstanceBubbles)
ns.On("ZONE_CHANGED_NEW_AREA", ns.ApplyInstanceBubbles)
