-- Options window: Esc > Options > AddOns > TrainerPlan (or /trainer options).
local _, ns = ...

local function refreshPanel() ns.Panel:Refresh() end

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    ns.MinimapButton.Checkbox(o)
    o:Checkbox("announce", "Announce on level up",
        "When you level up, list in chat what your class trainer has for you at the new level.")
    o:Checkbox("showPanel", "Show the \"Train now\" panel",
        "An on-screen list of the spells you can train right now, with each cost and the total. "
        .. "Hidden when there's nothing to train. Move it in Edit Mode.", refreshPanel)
    o:Checkbox("panelShowNext", "Show what's next in panel",
        "Also list the spells that become available at your next trainer level, with each cost and the total.",
        refreshPanel)
    o:Dropdown("panelAnchor", "Panel pin point", ns.Panel.ANCHORS,
        "The point of the panel that stays put while its list grows and shrinks. "
        .. "Changing it doesn't move the panel.", refreshPanel)
    o:End()
end)
