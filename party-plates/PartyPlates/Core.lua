-- Settings and colour helpers. Shared helpers, events and settings loading
-- are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    border = true,      -- bright border around party members' health bars
    borderColor = "ffffd100", -- AARRGGBB, as the options' colour swatch stores it (gold)
    scale = 1.2,        -- party members' plates: thicker health bar, bigger name
    classColors = true, -- party members' health bars in their class colour
    onTop = true,       -- party members' plates draw above everyone else's
}

ns.BORDER_SIZE = 2

-- r, g, b (0-1) from an "AARRGGBB" or "RRGGBB" hex string; nil if it isn't one.
function ns.ParseColor(hex)
    if type(hex) ~= "string" then return nil end
    hex = hex:gsub("^#", "")
    if #hex == 8 then hex = hex:sub(3) end
    if #hex ~= 6 or hex:find("[^%x]") then return nil end
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

-- The border colour setting as r, g, b, falling back to the default.
function ns.BorderColor()
    local r, g, b = ns.ParseColor(ns.settings.borderColor)
    if not r then r, g, b = ns.ParseColor(ns.DEFAULTS.borderColor) end
    return r, g, b
end
