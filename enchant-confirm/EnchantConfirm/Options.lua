-- Options window: Esc > Options > AddOns > EnchantConfirm.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("skip", "Skip the replace-enchant question",
        "When on, enchanting an item from the profession window replaces its enchant without asking. "
            .. "The \"Skip confirm?\" tick left of the Enchant button changes the same setting.",
        function() for _, fn in ipairs(ns.changed) do fn() end end)
    o:End()
end)
