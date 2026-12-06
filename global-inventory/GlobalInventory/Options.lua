-- Options window: Esc > Options > AddOns > GlobalInventory. Also the "Forget a
-- character" button, which asks for confirmation before deleting saved data.
local _, ns = ...

local function forget(guid)
    ns.store:Forget(guid)
    ns.API.Forgot(guid)
end

local function pickCharacter()
    MenuUtil.CreateContextMenu(nil, function(_, root)
        root:CreateTitle("Forget a character")
        local any
        for _, guid in ipairs(ns.store:AllCharacters()) do
            local rec = ns.store:Char(guid)
            if guid ~= ns.guid and rec then
                local label = (ns.FullName(rec.name, rec.surname) or "?") .. " — " .. (rec.realmName or "?") .. " (" .. (rec.faction or "?") .. ")"
                any = true
                root:CreateButton(label, function()
                    StaticPopup_Show("GLOBALINVENTORY_FORGET", label, nil, guid)
                end)
            end
        end
        if not any then root:CreateTitle("No other characters") end
    end)
end

ns.OnLoaded(function()
    StaticPopupDialogs["GLOBALINVENTORY_FORGET"] = {
        text = "Forget everything GlobalInventory knows about %s?",
        button1 = YES,
        button2 = NO,
        OnAccept = function(_, guid) forget(guid) end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }

    local o = ns.Options
    o:Begin()
    o:Checkbox("showMinimap", "Show minimap button",
        "Show the GlobalInventory button on the minimap.", function() ns.Minimap:Refresh() end)
    o:Checkbox("tooltips", "Show counts in item tooltips",
        "Add a line to item tooltips with how many you own across your characters.")
    o:Dropdown("tooltipModifier", "Show counts", ns.MODIFIER_CHOICES,
        "Show the counts always, or only while a key is held. Without the key, tooltips of items you own say \"Hold Alt for details\".")
    o:Checkbox("bagGoldTotal", "Show total gold in bags",
        "Show the gold of all your characters on this realm and faction in your bags, left of your own gold.", ns.RefreshBagGold)
    o:Checkbox("bagGoldTooltip", "Gold per character on hover",
        "Hovering the gold in your bags lists how much each of your characters on this realm and faction has.")
    o:Button("Forget a character", "Forget...", pickCharacter,
        "Delete everything saved about one of your other characters.")
    o:End()
end)
