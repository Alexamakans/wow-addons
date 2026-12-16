-- Right-click menus: tag a player as kill on sight (asks for a reason) or remove the tag.
local _, ns = ...

local MENUS = { "PLAYER", "ENEMY_PLAYER", "PARTY", "RAID_PLAYER", "FRIEND", "TARGET" }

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
            ns.Prompt({
                text = "Kill on sight: reason for " .. name,
                maxLetters = 100,
                onAccept = function(text) ns.Store:Tag(name, ns.Codec.CapReason(text), info) end,
            })
        end)
    end
end

if Menu and Menu.ModifyMenu then
    for _, which in ipairs(MENUS) do Menu.ModifyMenu("MENU_UNIT_" .. which, addEntry) end
end
