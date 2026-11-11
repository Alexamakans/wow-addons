-- Settings, the saved lists and who "this character" is. Shared helpers, events and
-- settings loading are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    destination = "",
    autofill = true,
    keepPotions = true,
    keepElixirs = true,
    keepFlasks = true,
    keepFood = true,
    keepBandages = true,
    keepReagents = true,
    keepAmmo = true,
    keepTools = true,
    autoSend = false,
}

-- Characters are grouped like GlobalInventory's: realm number plus faction.
function ns.GroupKey()
    return tostring(ns.RealmID(UnitGUID("player")) or "?") .. "-" .. (UnitFactionGroup("player") or "Neutral")
end

-- Whether a recipient name is the logged-in character ("<first> <last>").
function ns.IsSelf(name)
    if type(name) ~= "string" or name == "" then return false end
    local me = ns.PlayerFullName()
    return type(me) == "string" and me:lower() == name:lower()
end

-- Characters of this group that have logged in with MailStash, sorted, without self.
function ns.KnownCharacters()
    local out = {}
    for name in pairs(ns.data.chars[ns.GroupKey()] or {}) do
        if not ns.IsSelf(name) then out[#out + 1] = name end
    end
    table.sort(out)
    return out
end

ns.OnLoaded(function()
    MailStashData = MailStashData or {}
    local d = MailStashData
    d.keep = d.keep or {}
    d.send = d.send or {}
    d.routes = d.routes or {}
    d.chars = d.chars or {}
    ns.data = d
end)

ns.On("PLAYER_LOGIN", function()
    local key, me = ns.GroupKey(), ns.PlayerFullName()
    if not ns.data or type(me) ~= "string" or me == "" then return end
    ns.data.chars[key] = ns.data.chars[key] or {}
    ns.data.chars[key][me] = true
end)
