-- Whether a bag item is mailed, and to whom. Pure: items are { id, classID, subClassID, quality }.
local _, ns = ...

local Rules = {}
ns.Rules = Rules

-- Profession tools that aren't a category of their own (item IDs, build 1.60.1).
Rules.TOOLS = {
    [2901] = true,  -- Mining Pick
    [7005] = true,  -- Skinning Knife
    [5956] = true,  -- Blacksmith Hammer
    [6219] = true,  -- Arclight Spanner
    [10498] = true, -- Gyromatic Micro-Adjustor
    [6218] = true,  -- Runed Copper Rod
    [6339] = true,  -- Runed Silver Rod
    [11130] = true, -- Runed Golden Rod
    [11145] = true, -- Runed Truesilver Rod
    [16207] = true, -- Runed Arcanite Rod
    [260811] = true, -- Gnomish Army Knife
    [6206] = true,   -- Rock Chipper ("serves as a mining pick")
    [271965] = true, -- Jewelcrafting Chisel
}

-- Camping gear (item IDs, build 1.60.1): the campsite kits and furniture, and the
-- flint and tinder and simple wood a campfire is made with. None has a category of its own.
Rules.CAMPING = {
    [4471] = true,   -- Flint and Tinder
    [4470] = true,   -- Simple Wood
    [279981] = true, -- Basic Campfire Kit
    [279961] = true, -- Journeyman Campfire Kit
    [279974] = true, -- Expert Campfire Kit
    [279978] = true, -- Camp Tent
    [279979] = true, -- Camp Chair
}

-- Default keep categories: class, subclass (nil = any), the toggle and the reason shown.
Rules.CATEGORY = {
    { 0, 1, "keepPotions", "potion" },
    { 0, 2, "keepElixirs", "elixir" },
    { 0, 3, "keepFlasks", "flask" },
    { 0, 5, "keepFood", "food" },
    { 0, 7, "keepBandages", "bandage" },
    { 15, 1, "keepReagents", "reagent" }, -- Miscellaneous → Reagent (class reagents on Forever)
    { 5, nil, "keepReagents", "reagent" },
    { 6, nil, "keepAmmo", "ammo" },
    { 2, 20, "keepTools", "tool" },      -- fishing poles
    { 2, nil, "keepGear", "gear" },      -- weapons (after fishing poles, so those stay tools)
    { 4, nil, "keepGear", "gear" },      -- armor
}

-- The routing rule for an item: an item-ID rule, else the first matching category rule.
function Rules.Route(item, routes)
    for _, r in ipairs(routes or {}) do
        if r.item and r.item == item.id then return r end
    end
    for _, r in ipairs(routes or {}) do
        if not r.item and r.class == item.classID and (r.subclass == nil or r.subclass == item.subClassID) then
            return r
        end
    end
end

local POOR = Enum and Enum.ItemQuality and Enum.ItemQuality.Poor or 0

local function defaultKeep(item, settings)
    if settings.keepJunk and item.quality == POOR then return "junk" end -- grey items, for the vendor
    if settings.keepTools and Rules.TOOLS[item.id] then return "tool" end
    if settings.keepCamping and Rules.CAMPING[item.id] then return "camping" end
    for _, c in ipairs(Rules.CATEGORY) do
        if settings[c[3]] and item.classID == c[1] and (c[2] == nil or item.subClassID == c[2]) then
            return c[4]
        end
    end
end

-- "keep", reason  or  "send", destination.
-- Order: keep list → route to self → always-send / route → default category → send.
function Rules.Decide(item, lists, settings, isSelf)
    if lists.keep[item.id] then return "keep", "keep list" end
    local route = Rules.Route(item, lists.routes)
    if route and isSelf(route.to) then return "keep", "route to self" end
    if route then return "send", route.to end
    if lists.send[item.id] then return "send", settings.destination end
    local reason = defaultKeep(item, settings)
    if reason then return "keep", reason end
    return "send", settings.destination
end
