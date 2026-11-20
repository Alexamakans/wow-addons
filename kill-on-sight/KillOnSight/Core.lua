-- Settings. Shared helpers, events and settings loading are in Common.lua.
local _, ns = ...

ns.DEFAULTS = {
    borderColor = "ffff2020",
    glow = true,
    scale = 1.25,
    sound = true,
    soundCooldown = 60,
    debug = false,
    windowPoint = "CENTER",
    windowX = 0,
    windowY = 0,
}

-- "just now" / "5 min ago" / "2 h ago" / "3 d ago".
function ns.Ago(seconds)
    seconds = math.max(0, seconds or 0)
    if seconds < 60 then return "just now" end
    if seconds < 3600 then return math.floor(seconds / 60) .. " min ago" end
    if seconds < 86400 then return math.floor(seconds / 3600) .. " h ago" end
    return math.floor(seconds / 86400) .. " d ago"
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
