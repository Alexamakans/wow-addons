-- Item price keys: "<itemID>", or "<itemID>:<suffix>" for random-suffix items,
-- so "of the Eagle" and "of the Bear" variants are priced separately. Pure Lua.
local _, ns = ...

local Key = {}
ns.Key = Key

function Key.Make(itemID, suffix)
    if suffix and suffix ~= 0 then return itemID .. ":" .. suffix end
    return tostring(itemID)
end

-- item:<id>:<enchant>:<g1>:<g2>:<g3>:<g4>:<suffix>; empty fields count as 0.
function Key.FromLink(link)
    if type(link) ~= "string" then return nil end
    local body = link:match("item:([%-%d:]*)")
    if not body or body == "" then return nil end
    local fields = {}
    for field in (body .. ":"):gmatch("([^:]*):") do
        fields[#fields + 1] = tonumber(field) or 0
    end
    local id = fields[1]
    if not id or id == 0 then return nil end
    return Key.Make(id, fields[7] or 0)
end
