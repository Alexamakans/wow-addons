-- The saved notes, all in the account-wide NotesData so any character can read any
-- other's:
--   data.text                  the account note
--   data.characters[key]       a character's note; key = "First Last-Realm" (Forever:
--                              the realm number, its realm name is empty)
-- A note emptied out is removed, so the character list only holds characters with notes.
local _, ns = ...
local Store = {}
ns.Store = Store

function Store.Init(data)
    data.text = data.text or ""
    data.characters = data.characters or {}
    return data
end

function Store.Key(name, realm)
    return name .. "-" .. realm
end

-- Names have no hyphen, so the first one ends the name; realms may have them.
function Store.Split(key)
    return key:match("^([^-]*)-(.*)$")
end

function Store.Character(data, key)
    return data.characters[key] or ""
end

function Store.SetCharacter(data, key, text)
    data.characters[key] = text ~= "" and text or nil
end

-- Character notes used to be per character (NotesCharacterData); move one in unless
-- the character already has a note here.
function Store.Migrate(data, key, old)
    if type(old) == "table" and type(old.text) == "string" and old.text ~= ""
        and not data.characters[key] then
        data.characters[key] = old.text
    end
end

-- Moves a note saved under an old key (no realm, as Forever's empty realm name gave)
-- to the new one, unless the new key already has a note: then both are kept.
function Store.Rekey(data, from, to)
    local text = data.characters[from]
    if from == to or text == nil or data.characters[to] then return end
    data.characters[to], data.characters[from] = text, nil
end

-- { key, label } for every character with a note, and `me` even without one: all A to Z
-- by label. The realm is in the label only when it isn't my realm.
function Store.List(data, me)
    local _, myRealm = Store.Split(me)
    local function item(key)
        local name, realm = Store.Split(key)
        local shown = realm:match("^%d+$") and ("realm " .. realm) or realm
        if realm == myRealm or realm == "" then shown = nil end
        return { key = key, label = shown and ("%s (%s)"):format(name, shown) or name }
    end
    local list = { item(me) }
    for key in pairs(data.characters) do
        if key ~= me then list[#list + 1] = item(key) end
    end
    table.sort(list, function(a, b)
        local la, lb = a.label:lower(), b.label:lower()
        if la ~= lb then return la < lb end
        return a.key < b.key
    end)
    return list
end
