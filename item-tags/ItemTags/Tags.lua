-- The tag store: user-defined tags (name + "AARRGGBB" colour) and which item has which,
-- account-wide by item ID, in ItemTagsData. An item has at most one tag.
local _, ns = ...
local Tags = {}
ns.Tags = Tags

Tags.REMOVE = 0 -- the paint brush that removes tags; tag IDs start at 1

local DEFAULT_TAGS = {
    { name = "Crafting", color = "FFFFD100" },
    { name = "Vendor", color = "FFFF2020" },
    { name = "AH", color = "FF20FF20" },
}
-- Colours for new tags, first unused one wins.
local PALETTE = { "FF3FA9F5", "FFB26BFF", "FFFF8C1A", "FFFF5FA2", "FF2ED6C4", "FFFFFFFF" }

local data -- ItemTagsData once loaded
local listeners = {}

local function changed()
    for _, fn in ipairs(listeners) do fn() end
end

ns.OnLoaded(function()
    if type(ItemTagsData) ~= "table" then
        ItemTagsData = { tags = {}, nextID = 1, items = {} }
        for _, t in ipairs(DEFAULT_TAGS) do
            table.insert(ItemTagsData.tags, { id = ItemTagsData.nextID, name = t.name, color = t.color })
            ItemTagsData.nextID = ItemTagsData.nextID + 1
        end
    end
    data = ItemTagsData
    data.tags = data.tags or {}
    data.items = data.items or {}
    local maxID = 0
    for _, t in ipairs(data.tags) do maxID = math.max(maxID, t.id) end
    data.nextID = math.max(data.nextID or 1, maxID + 1)
    for itemID, tagID in pairs(data.items) do
        if not Tags:Get(tagID) then data.items[itemID] = nil end
    end
end)

-- fn() runs after every change.
function Tags:OnChange(fn)
    listeners[#listeners + 1] = fn
end

-- The tags in display order. Don't modify the result.
function Tags:List()
    return data and data.tags or {}
end

function Tags:Get(tagID)
    for _, t in ipairs(self:List()) do
        if t.id == tagID then return t end
    end
    return nil
end

-- The item's tag, or nil.
function Tags:ItemTag(itemID)
    if itemID == nil or data == nil then return nil end
    return self:Get(data.items[itemID])
end

function Tags:SetItemTag(itemID, tagID)
    if itemID == nil or data == nil then return end
    if tagID ~= nil and not self:Get(tagID) then return end
    if data.items[itemID] == tagID then return end
    data.items[itemID] = tagID
    changed()
end

-- One paint-mode click: the brush tag is set, or removed if the item already has it.
-- Tags.REMOVE removes the item's tag.
function Tags:Paint(itemID, brush)
    if itemID == nil or data == nil then return end
    if brush == Tags.REMOVE or data.items[itemID] == brush then
        self:SetItemTag(itemID, nil)
    else
        self:SetItemTag(itemID, brush)
    end
end

-- Adds a tag at the end; returns its ID.
function Tags:Add(name, color)
    if data == nil then return nil end
    local id = data.nextID
    data.nextID = id + 1
    table.insert(data.tags, { id = id, name = name, color = color })
    changed()
    return id
end

-- False (and nothing changes) when the trimmed name is empty.
function Tags:Rename(tagID, name)
    local tag = self:Get(tagID)
    name = name and name:match("^%s*(.-)%s*$") or ""
    if not tag or name == "" then return false end
    if tag.name ~= name then
        tag.name = name
        changed()
    end
    return true
end

function Tags:SetColor(tagID, color)
    local tag = self:Get(tagID)
    if not tag or tag.color == color then return end
    tag.color = color
    changed()
end

-- Deletes the tag and untags every item that had it.
function Tags:Delete(tagID)
    if data == nil then return end
    for i, t in ipairs(data.tags) do
        if t.id == tagID then
            table.remove(data.tags, i)
            for itemID, id in pairs(data.items) do
                if id == tagID then data.items[itemID] = nil end
            end
            changed()
            return
        end
    end
end

function Tags:ItemCount(tagID)
    local n = 0
    for _, id in pairs(data and data.items or {}) do
        if id == tagID then n = n + 1 end
    end
    return n
end

-- A colour for a new tag: the first palette colour no tag uses.
function Tags:NextColor()
    local used = {}
    for _, t in ipairs(self:List()) do used[t.color] = true end
    for _, c in ipairs(PALETTE) do
        if not used[c] then return c end
    end
    return PALETTE[1]
end

-- "FFRRGGBB" from components 0 to 1.
function Tags.ColorHex(r, g, b)
    local function byte(v) return math.floor(math.max(0, math.min(1, v)) * 255 + 0.5) end
    return ("FF%02X%02X%02X"):format(byte(r), byte(g), byte(b))
end
