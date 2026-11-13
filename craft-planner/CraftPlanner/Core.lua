-- Settings, the saved recipe store and the current realm+faction group. Shared
-- helpers, events and settings loading are in Common.lua.
local _, ns = ...
ns.COLOR = "ffd23f"

ns.DEFAULTS = { prices = true, reagentExtra = true, recipeExtra = true, source = "curHigh", outputSource = "curLow", display = "tree", tracker = true }

ns.Now = time

-- "<realm id>-<faction>". Computed on first use and then kept: the GUID can be
-- nil very early after login.
local group
function ns.Group()
    if not group then
        local realm = ns.RealmID(UnitGUID("player"))
        local faction = UnitFactionGroup("player")
        if realm and faction then group = realm .. "-" .. faction end
    end
    return group
end

ns.OnLoaded(function()
    CraftPlannerData = CraftPlannerData or {}
    ns.recipes = ns.Recipes.New(CraftPlannerData)
    ns.queue = ns.Queue.New(CraftPlannerData)
end)

-- Redraws: every UI file registers its redraw with ns.OnRefresh; ns.Refresh runs them all,
-- once, 0.2 s after the first call (calls within that time share the redraw).
local refreshers, refreshPending = {}, false

function ns.OnRefresh(fn)
    refreshers[#refreshers + 1] = fn
end

function ns.Refresh()
    if refreshPending then return end
    refreshPending = true
    C_Timer.After(0.2, function()
        refreshPending = false
        for _, fn in ipairs(refreshers) do fn() end
    end)
end
