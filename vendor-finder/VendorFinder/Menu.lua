-- "Find a vendor for them" on players' right-click menus: party and raid frames, a
-- targeted friendly player, and names in chat or the friends list.
local _, ns = ...

local MENUS = { "PARTY", "RAID_PLAYER", "RAID", "PLAYER", "FRIEND" }

local function addEntry(_, root, context)
    local name = context and context.name
    if type(name) ~= "string" or ns.IsSecret(name) or name == "" then return end
    local server = context.server
    if type(server) == "string" and not ns.IsSecret(server) and server ~= "" then
        name = name .. "-" .. server
    end
    local unit = context.unit
    if unit and (ns.IsSecret(unit) or UnitIsUnit(unit, "player")) then return end
    root:CreateDivider()
    root:CreateButton("Find a vendor for them", function() ns.Window:Find("", name, unit) end)
end

if Menu and Menu.ModifyMenu then
    for _, which in ipairs(MENUS) do Menu.ModifyMenu("MENU_UNIT_" .. which, addEntry) end
end
