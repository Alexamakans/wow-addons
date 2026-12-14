-- Item price keys: "<itemID>", or "<itemID>:<suffix>" for random-suffix items,
-- so "of the Eagle" and "of the Bear" variants are priced separately. The helpers
-- live in Common.lua (ns.ItemKey, ns.ItemKeyFromLink), shared with LootTracker.
local _, ns = ...

local Key = {}
ns.Key = Key

Key.Make = ns.ItemKey
Key.FromLink = ns.ItemKeyFromLink
