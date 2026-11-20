-- Settings. Shared helpers, events and settings loading are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    borderColor = "ffff2020",
    glow = true,
    scale = 1.25,
    sound = true,
    popup = true,
    soundCooldown = 60,
    debug = false,
    windowPoint = "CENTER",
    windowX = 0,
    windowY = 0,
}

-- "just now", "5 minutes ago", "an hour ago", "yesterday", "3 weeks ago", "2 years ago".
local SPANS = {
    { 60, "minute" }, { 3600, "hour" }, { 86400, "day" },
    { 7 * 86400, "week" }, { 30 * 86400, "month" }, { 365 * 86400, "year" },
}

function ns.Ago(seconds)
    seconds = math.max(0, seconds or 0)
    if seconds < 60 then return "just now" end
    local span = SPANS[1]
    for _, s in ipairs(SPANS) do
        if seconds >= s[1] then span = s end
    end
    local n = math.floor(seconds / span[1])
    if n == 1 then
        if span[2] == "day" then return "yesterday" end
        return (span[2] == "hour" and "an " or "a ") .. span[2] .. " ago"
    end
    return n .. " " .. span[2] .. "s ago"
end

-- The game wraps only at spaces and cuts a longer word off with "...", so words wider
-- than `width` are broken with newlines where they reach it. `meter` is a font string
-- in the font the text will be shown in.
function ns.BreakLongWords(text, width, meter)
    return (text:gsub("%S+", function(word)
        meter:SetText(word)
        if meter:GetUnboundedStringWidth() <= width then return nil end
        local lines, line = {}, ""
        for char in word:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
            meter:SetText(line .. char)
            if line ~= "" and meter:GetUnboundedStringWidth() > width then
                lines[#lines + 1] = line
                line = char
            else
                line = line .. char
            end
        end
        lines[#lines + 1] = line
        return table.concat(lines, "\n")
    end))
end
