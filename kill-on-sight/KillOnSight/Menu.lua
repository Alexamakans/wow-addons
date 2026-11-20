-- Right-click menus: tag a player as kill on sight (asks for a reason) or remove the tag.
local _, ns = ...

local MENUS = { "PLAYER", "ENEMY_PLAYER", "PARTY", "RAID_PLAYER", "FRIEND", "TARGET" }

local function editBoxOf(dialog)
    return (dialog.GetEditBox and dialog:GetEditBox()) or dialog.EditBox or dialog.editBox
end

local function accept(dialog, data)
    data = data or dialog.data
    local box = editBoxOf(dialog)
    if not (data and data.name and box) then return end
    ns.Store:Tag(data.name, ns.Codec.CapReason(box:GetText() or ""), data.info)
end

local function registerPopup()
    StaticPopupDialogs["KILLONSIGHT_REASON"] = {
        text = "Kill on sight: reason for %s",
        button1 = ACCEPT,
        button2 = CANCEL,
        hasEditBox = 1,
        maxLetters = 100,
        OnShow = function(dialog)
            local box = editBoxOf(dialog)
            if box then box:SetText(""); box:SetFocus() end
        end,
        OnAccept = function(dialog, data) accept(dialog, data) end,
        EditBoxOnEnterPressed = function(box)
            local dialog = box:GetParent()
            accept(dialog, dialog.data)
            dialog:Hide()
        end,
        EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
end

local function addEntry(_, root, context)
    local name = ns.MenuFullName(context)
    if not name then return end
    local unit = context.unit
    if unit and (ns.IsSecret(unit) or UnitIsUnit(unit, "player")) then return end
    if ns.SameName(name, ns.PlayerFullName()) then return end
    root:CreateDivider()
    if ns.Store:OwnEntry(name) then
        root:CreateButton("Remove kill on sight", function() ns.Store:Untag(name) end)
    else
        root:CreateButton("Kill on sight", function()
            local info
            if unit then
                local n, i = ns.Detect.UnitInfo(unit)
                if n and ns.SameName(n, name) then info = i end
            end
            StaticPopup_Show("KILLONSIGHT_REASON", name, nil, { name = name, info = info })
        end)
    end
end

if Menu and Menu.ModifyMenu then
    registerPopup()
    for _, which in ipairs(MENUS) do Menu.ModifyMenu("MENU_UNIT_" .. which, addEntry) end
end
