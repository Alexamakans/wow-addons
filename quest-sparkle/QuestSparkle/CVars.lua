-- The soft-target CVars that give the faced object a nameplate and a tooltip.
-- The originals are saved the first time one is changed and put back when the
-- addon is turned off. Fishing changes some of the same ones while a pole is
-- equipped and puts its saved values back afterwards, so Apply runs again
-- every few seconds.
local _, ns = ...
local CVars = {}
ns.CVars = CVars

CVars.WANT = {
    SoftTargetInteract = "3",          -- soft interact with keyboard and gamepad
    SoftTargetInteractArc = "2",       -- widest arc
    SoftTargetInteractRange = "30",    -- the game caps the reach at about 20-25 yards
    SoftTargetNameplateInteract = "1", -- the faced object gets a nameplate
    SoftTargetTooltipInteract = "1",   -- and a tooltip, read through GetWorldCursor
}

local function same(a, b)
    return a == b or (tonumber(a) ~= nil and tonumber(a) == tonumber(b))
end

function CVars.Apply()
    local saved = ns.state.cvars
    for name, value in pairs(CVars.WANT) do
        local current = GetCVar(name)
        if current ~= nil and not same(current, value) then -- nil: not on this client
            if saved[name] == nil then saved[name] = current end
            SetCVar(name, value)
        end
    end
end

function CVars.Restore()
    local saved = ns.state.cvars
    for name, original in pairs(saved) do
        SetCVar(name, original)
        saved[name] = nil
    end
end
