-- Settings, the saved lists and who "this character" is. Shared helpers, events and
-- settings loading are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    destination = "",
    autofill = true,
    keepRecipient = true,
    keepPotions = true,
    keepElixirs = true,
    keepFlasks = true,
    keepFood = true,
    keepBandages = true,
    keepReagents = true,
    keepAmmo = true,
    keepTools = true,
    keepCamping = true,
    keepGear = true,
    keepJunk = true,
    autoSend = false,
    showPanel = true,
}

-- Characters are grouped like GlobalInventory's: realm number plus faction.
function ns.GroupKey()
    return ns.Group() or (tostring(ns.MyRealmID() or "?") .. "-" .. (UnitFactionGroup("player") or "Neutral"))
end

-- Whether a recipient name is the logged-in character ("<first> <last>").
function ns.IsSelf(name)
    return ns.SameName(name, ns.PlayerFullName())
end

-- Edits to the saved lists, from the panel's menus and the options.
ns.Lists = {}

function ns.Lists.AlwaysKeep(id)
    ns.data.keep[id] = true
    ns.data.send[id] = nil
end

-- Sent even when a default category would keep it.
function ns.Lists.AlwaysSend(id)
    ns.data.keep[id] = nil
    ns.data.send[id] = true
end

-- Adds a routing rule ({ item } or { class, subclass }, and to), replacing any rule for
-- the same item or category.
function ns.Lists.SetRoute(rule)
    local routes = ns.data.routes
    for i = #routes, 1, -1 do
        local r = routes[i]
        if (rule.item and r.item == rule.item)
            or (not rule.item and not r.item and r.class == rule.class and r.subclass == rule.subclass) then
            table.remove(routes, i)
        end
    end
    table.insert(routes, rule)
end

function ns.Lists.RemoveRoute(rule)
    for i, r in ipairs(ns.data.routes) do
        if r == rule then
            table.remove(ns.data.routes, i)
            return
        end
    end
end

-- A typed recipient as a full name: "First Last" as typed (spelled like a known
-- character when it is one), or a first name alone when exactly one known character
-- has it. nil otherwise: on Forever a first name alone is not a character.
function ns.ResolveName(text)
    text = text and text:match("^%s*(.-)%s*$") or ""
    if text == "" then return nil end
    local chars = ns.data and ns.data.chars[ns.GroupKey()] or {}
    local found
    for name in pairs(chars) do
        if ns.SameName(name, text) then return name end
        local first = name:match("^(%S+)%s")
        if not text:find("%s") and first and first:lower() == text:lower() then
            if found then return nil end
            found = name
        end
    end
    if found then return found end
    local full = ns.SplitLeadingName(text)
    return full == text and full or nil
end

-- Names A to Z, ignoring case.
function ns.ByName(a, b)
    local la, lb = a:lower(), b:lower()
    if la ~= lb then return la < lb end
    return a < b
end

-- Characters of this group that have logged in with MailStash, A to Z, without self.
function ns.KnownCharacters()
    local out = {}
    for name in pairs(ns.data.chars[ns.GroupKey()] or {}) do
        if not ns.IsSelf(name) then out[#out + 1] = name end
    end
    table.sort(out, ns.ByName)
    return out
end

-- The default destination is per character (one alt's bank alt is another's main):
-- MailStashCharacter keeps it, and ns.settings.destination holds it while logged in so
-- the options dropdown and the rest of the addon read it like any setting. A character
-- without one yet starts from the account-wide value older versions saved.
ns.OnLoaded(function()
    MailStashCharacter = MailStashCharacter or {}
    if type(MailStashCharacter.destination) == "string" then
        ns.settings.destination = MailStashCharacter.destination
    end
    MailStashCharacter.destination = ns.settings.destination
end)

ns.On("PLAYER_LOGOUT", function()
    if ns.settings and MailStashCharacter then
        MailStashCharacter.destination = ns.settings.destination
    end
end)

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
