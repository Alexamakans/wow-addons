-- The saved notes, all in the account-wide NotesData so any character can read any
-- other's:
--   data.text                  the account note
--   data.characters[key]       a character's note; key = "First Last-Realm"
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

-- { key, label } for every character with a note, and `me` even without one: all A to Z
-- by label. The realm is in the label only when it isn't my realm.
function Store.List(data, me)
    local _, myRealm = Store.Split(me)
    local function item(key)
        local name, realm = Store.Split(key)
        return { key = key, label = realm == myRealm and name or ("%s (%s)"):format(name, realm) }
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
