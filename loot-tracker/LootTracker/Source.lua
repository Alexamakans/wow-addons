-- Source keys, pure Lua. What a loot window came from:
--   npc:<npcID>            a corpse
--   npc:<npcID>:<spellID>  the same mob through a profession or ability (Skinning,
--                          Herb Gathering, Mining, Pick Pocket...), counted apart
--   obj:<entryID>          a world object: chest, herb, ore vein, fishing pool
--   item:<itemID>          a container item opened from the bags (clams, lockboxes)
--   fish:<zone>            fishing in open water
--   unknown                anything else
local _, ns = ...

local Source = {}
ns.Source = Source

-- The kind and ID in a GUID: "Creature-0-1-2-3-<npcID>-<spawn>" gives "npc", npcID;
-- "GameObject-...-<entryID>-..." gives "obj", entryID. Vehicles and pets count as
-- npcs. nil for players, items and anything else.
function Source.FromGUID(guid)
    if type(guid) ~= "string" then return nil end
    local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    if not kind then return nil end
    if kind == "Creature" or kind == "Vehicle" or kind == "Pet" then
        return "npc", tonumber(id)
    elseif kind == "GameObject" then
        return "obj", tonumber(id)
    end
    return nil
end

-- The key for a corpse or object GUID; spellID is a recent cast that opened it
-- (only used for npcs: Skinning a corpse is a different loot from looting it).
function Source.Key(guid, spellID)
    local kind, id = Source.FromGUID(guid)
    if not kind then return nil end
    if kind == "npc" and spellID then return "npc:" .. id .. ":" .. spellID end
    return kind .. ":" .. id
end

function Source.ItemKey(itemID) return "item:" .. itemID end
function Source.FishKey(zone) return "fish:" .. (zone or "?") end

-- The NPC ID in an npc key, for names cached per NPC.
function Source.NpcID(key)
    local id = key:match("^npc:(%d+)")
    return id and tonumber(id)
end

-- The spell in an "npc:<id>:<spellID>" key.
function Source.SpellID(key)
    local id = key:match("^npc:%d+:(%d+)$")
    return id and tonumber(id)
end

-- A Lua pattern for a game format string ("You receive loot: %sx%d"): %s captures
-- anything, %d a number, everything else matches itself.
function Source.Pattern(fmt)
    local out = fmt:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
    out = out:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
    return "^" .. out .. "$"
end

-- The item link and count in a "you receive loot" chat line, given the game's
-- LOOT_ITEM_SELF_MULTIPLE and LOOT_ITEM_SELF strings. nil for any other line.
function Source.ParseReceived(text, multiple, single)
    if type(text) ~= "string" then return nil end
    -- The message may end with a full stop the format string doesn't have.
    text = text:gsub("%.$", "")
    local link, n = text:match(Source.Pattern(multiple))
    if link then return link, tonumber(n) end
    link = text:match(Source.Pattern(single))
    if link then return link, 1 end
end

-- Spells that open a loot window on a corpse or object for a profession or ability.
-- These are only named; the key carries any spell cast just before the loot
-- window, so a spell missing here still counts apart, under its spell name.
Source.SPELL_LABELS = {
    skin = "Skinning", herb = "Herbalism", mine = "Mining",
    pick = "Pick Pocket", eng = "Engineering",
}
