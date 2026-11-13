-- Hides the messages Questie posts to group chat ("{rt1} Questie: Picked up ...",
-- "{rt1} Questie: [Quest] completed!"), yours and your group's. Messages Questie
-- prints only in your own chat window ("[Questie] ...") are left alone.
local _, ns = ...
ns.COLOR = "f0c040"

ns.DEFAULTS = {
    enabled = true,
}

-- The chats Questie announces to.
ns.EVENTS = {
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
    "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
}

-- Whether a chat message is a Questie announcement. Questie starts them with a raid
-- marker and its name: "{rt1} Questie: ", "{rt1} Questie : " (frFR), "{звезда} Questie: "
-- (ruRU). Questie's own chat filter, when it runs first, swaps that start for its logo.
function ns.IsAnnouncement(msg)
    if type(msg) ~= "string" then return false end
    if msg:find("^%s*{[^}]*}%s*Questie%s?:") then return true end
    return msg:lower():find("^%s*|t[^|]*questie%.png[^|]*|t") ~= nil
end

-- Chat filters get (chatFrame, event, msg, ...); returning true hides the message.
-- The game only calls filters with messages addons may read, so no secret checks here.
local function filter(_, _, msg)
    return ns.settings ~= nil and ns.settings.enabled and ns.IsAnnouncement(msg)
end

-- Registering a filter can fail while the chat code is still setting up (Questie has
-- seen CreateSecureFiltersArray errors): try again shortly.
local function addFilter(event, tries)
    local add = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
    local ok = pcall(add, event, filter)
    if not ok and tries > 0 then
        C_Timer.After(0.5, function() addFilter(event, tries - 1) end)
    end
end

for _, event in ipairs(ns.EVENTS) do addFilter(event, 10) end
