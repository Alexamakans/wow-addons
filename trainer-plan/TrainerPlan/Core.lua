-- Settings, saved trainer data and trainer helpers. Shared helpers, events
-- and settings loading are in Common.lua.
local _, ns = ...
ns.COLOR = "ffd27f"

ns.DEFAULTS = {
    showMinimap = true, -- the minimap button
    minimapAngle = 305, -- where it sits on the minimap's edge (degrees)
    announce = true, -- chat message on level up listing what's new at the trainer
    -- Trainer window filters, as on a real trainer.
    showAvailable = true,
    showUnavailable = true,
    showKnown = false,
    -- Where the window was dragged to.
    windowPoint = "CENTER",
    windowX = 0,
    windowY = 0,
    -- "Train now" panel: shown when there's something to train; moved in Edit Mode.
    showPanel = true,
    panelShowNext = true, -- also list the spells coming at the next level
    panelAnchor = "TOPRIGHT", -- the point that stays put as the panel grows and shrinks
    -- Saved position: anchored at panelAnchor once the panel has been shown.
    panelPoint = "TOPRIGHT",
    panelRelPoint = "TOPRIGHT",
    panelX = -230,
    panelY = -260,
}

-- Copper as gold/silver/copper with coin icons; "Free" for nothing.
function ns.CostText(copper)
    return copper > 0 and ns.MoneyText(copper) or "Free"
end

-- The spell's tooltip next to `owner`; just the name when the spell ID is unknown.
function ns.ShowServiceTooltip(owner, s)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if s.spellID then
        GameTooltip:SetSpellByID(s.spellID)
    else
        GameTooltip:SetText(ns.Plan.Label(s))
    end
    GameTooltip:Show()
end

-- Identifies a trainer service across scans: "Frostbolt|Rank 2".
function ns.Key(s)
    return s.name .. "|" .. (s.rank or "")
end

-- The player's class token ("MAGE", "WARRIOR", ...): trainer data is keyed on it.
function ns.Class()
    local _, class = UnitClass("player")
    return class
end

-- The player's race token ("Dwarf", "Scourge", ...): some spells are only
-- taught to some races.
function ns.Race()
    local _, race = UnitRace("player")
    return race
end

ns.OnLoaded(function()
    -- Account-wide trainer data, keyed on class:
    -- TrainerPlanData[class] = {
    --     updated = time(),
    --     visitedRaces = { [race] = true },          -- races that have visited the trainer
    --     services = { ["name|rank"] = service },    -- service.races = { [race] = true }: taught to
    -- }
    TrainerPlanData = TrainerPlanData or {}
    ns.data = TrainerPlanData
end)
