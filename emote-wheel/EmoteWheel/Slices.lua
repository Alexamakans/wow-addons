-- A wheel slice is a game emote ({ emote = token }) or a typed line
-- ({ chat = "EMOTE"|"SAY"|"YELL", text = string, name = string|nil }).
local _, ns = ...
local Slices = {}
ns.Slices = Slices

-- Editor choices, in order: chat type and the slash command shown for it.
Slices.CHAT = { { "EMOTE", "/e" }, { "SAY", "/say" }, { "YELL", "/yell" } }
local SLASH = { EMOTE = "/e", SAY = "/say", YELL = "/yell" }

-- The first n bytes of text, backed up so a UTF-8 character is never split.
local function cut(text, n)
    if #text <= n then return text end
    while n > 0 do
        local b = text:byte(n + 1)
        if b < 0x80 or b >= 0xC0 then break end
        n = n - 1
    end
    return text:sub(1, n)
end

function Slices.Short(text, max)
    max = max or 14
    if #text <= max then return text end
    return (cut(text, max - 3):gsub("%s+$", "")) .. "..."
end

function Slices.Label(slice)
    if slice.emote then return ns.Emotes.Label(slice.emote) end
    if slice.name and slice.name ~= "" then return slice.name end
    return Slices.Short(slice.text)
end

function Slices.FullText(slice)
    if slice.emote then return nil end
    return SLASH[slice.chat] .. " " .. slice.text
end

function Slices.Clean(text)
    text = cut((text:gsub("^%s+", ""):gsub("%s+$", "")), 255)
    if text == "" then return nil end
    return text
end

-- Say and yell are protected: the game only sends them from a key press.
function Slices.NeedsKeyPress(slice)
    return slice.chat == "SAY" or slice.chat == "YELL"
end

function Slices.Perform(slice)
    if slice.emote then return ns.Emotes.Perform(slice.emote) end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    send(slice.text, slice.chat)
end
