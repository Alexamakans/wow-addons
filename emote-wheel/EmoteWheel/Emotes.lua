-- The game's emotes: every EMOTEn_TOKEN with its slash command (EMOTEn_CMD1, in the
-- client's language) as the label.
local _, ns = ...
local Emotes = {}
ns.Emotes = Emotes

local all, byToken

local function build()
    all, byToken = {}, {}
    local animated, speech = {}, {}
    for _, t in ipairs(_G.EmoteList or {}) do animated[t] = true end
    for _, t in ipairs(_G.TextEmoteSpeechList or {}) do speech[t] = true end
    local i = 1
    while i <= (tonumber(_G.MAXEMOTEINDEX) or 1000) do
        local token = _G["EMOTE" .. i .. "_TOKEN"]
        if type(token) ~= "string" then
            if not _G.MAXEMOTEINDEX then break end
        elseif not byToken[token] then
            local cmd = _G["EMOTE" .. i .. "_CMD1"]
            local label = type(cmd) == "string" and cmd:gsub("^/", "") or token:lower()
            label = label:sub(1, 1):upper() .. label:sub(2)
            local e = { token = token, label = label, animated = animated[token], speech = speech[token] }
            all[#all + 1] = e
            byToken[token] = e
        end
        i = i + 1
    end
    table.sort(all, function(a, b) return a.label:lower() < b.label:lower() end)
end

-- Every emote, sorted by label: { token, label, animated, speech }.
function Emotes.All()
    if not all then build() end
    return all
end

function Emotes.Get(token)
    if not byToken then build() end
    return byToken[token]
end

function Emotes.Label(token)
    local e = Emotes.Get(token)
    return e and e.label or (token:sub(1, 1) .. token:sub(2):lower())
end

-- Emotes at the current target, as typing the slash command does.
function Emotes.Perform(token)
    if C_ChatInfo and C_ChatInfo.PerformEmote then
        C_ChatInfo.PerformEmote(token)
    elseif DoEmote then
        DoEmote(token)
    end
end
