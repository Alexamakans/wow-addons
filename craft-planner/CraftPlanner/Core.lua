-- Settings and the saved store. The realm+faction group (ns.Group), shared
-- helpers, events and settings loading are in Common.lua.
local _, ns = ...
ns.COLOR = "ffd23f"

ns.DEFAULTS = { prices = true, reagentExtra = true, recipeExtra = true, buySource = "curHigh", sellSource = "curLow", vendorWhenHigher = true, ahCut = true, display = "tree", tracker = true }

-- Settings from before the shared prices: source (reagents) and outputSource (crafted item).
-- An unknown value is cleared, so the default applies.
function ns.MigrateSettings(saved)
    if saved.source ~= nil then
        saved.buySource = ns.Price.Valid(ns.Price.BUY_SOURCES, saved.source) and saved.source or nil
        saved.source = nil
    end
    if saved.outputSource ~= nil then
        saved.sellSource = ns.Price.Valid(ns.Price.SELL_SOURCES, saved.outputSource) and saved.outputSource or nil
        saved.outputSource = nil
    end
end

ns.Now = time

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
