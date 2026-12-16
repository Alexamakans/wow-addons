-- /pvplog toggles the window.
local _, ns = ...

SLASH_PVPLOG1 = "/pvplog"
SlashCmdList.PVPLOG = function()
    ns.Window:Toggle()
end

ns.MinimapButton.Setup({
    -- The player's faction crest; neutral until the faction is known.
    icon = function()
        local faction = UnitFactionGroup("player")
        if faction == "Horde" or faction == "Alliance" then
            return "Interface\\Icons\\PVPCurrency-Honor-" .. faction
        end
        return "Interface\\PVPFrame\\PVPCurrency-Honor-Neutral"
    end,
    click = "show or hide the PvP log",
    onClick = function() ns.Window:Toggle() end,
})
