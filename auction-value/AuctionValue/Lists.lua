-- Shopping lists: named lists of item keys with a wanted quantity. Pure Lua.
--
--   data.lists = { { name, show, items = { { key, want } } } }, in list order.
local _, ns = ...

local Lists = {}
Lists.__index = Lists
ns.Lists = Lists

function Lists.New(data)
    data.lists = data.lists or {}
    return setmetatable({ data = data }, Lists)
end

function Lists:Get(name)
    for _, l in ipairs(self.data.lists) do
        if l.name == name then return l end
    end
end

function Lists:All() return self.data.lists end

local function checkName(self, name)
    if type(name) ~= "string" or name:match("^%s*$") then return false, "empty name" end
    if self:Get(name) then return false, "a list with that name exists" end
    return true
end

function Lists:Create(name)
    local ok, why = checkName(self, name)
    if not ok then return nil, why end
    local l = { name = name, show = true, items = {} }
    self.data.lists[#self.data.lists + 1] = l
    return l
end

function Lists:Rename(name, new)
    local l = self:Get(name)
    if not l then return nil, "no such list" end
    if new == name then return l end
    local ok, why = checkName(self, new)
    if not ok then return nil, why end
    l.name = new
    return l
end

function Lists:Delete(name)
    for i, l in ipairs(self.data.lists) do
        if l.name == name then table.remove(self.data.lists, i); return true end
    end
end

local function line(l, key)
    for i, it in ipairs(l.items) do
        if it.key == key then return it, i end
    end
end

function Lists:Add(name, key, want)
    local l = self:Get(name)
    if not l or line(l, key) then return end
    l.items[#l.items + 1] = { key = key, want = math.max(1, math.floor(want or 1)) }
end

function Lists:SetWant(name, key, n)
    local l = self:Get(name)
    local it = l and line(l, key)
    if it then it.want = math.max(1, math.floor(n)) end
end

function Lists:Remove(name, key)
    local l = self:Get(name)
    if not l then return end
    local _, i = line(l, key)
    if i then table.remove(l.items, i) end
end

function Lists:SetShown(name, shown)
    local l = self:Get(name)
    if l then l.show = shown and true or false end
end
