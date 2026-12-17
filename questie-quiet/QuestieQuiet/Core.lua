-- Hides the messages Questie posts to group chat ("{rt1} Questie: Picked up ...",
-- "{rt1} Questie: [Quest] completed!"), yours and your group's, and their chat bubbles.
-- Messages Questie prints only in your own chat window ("[Questie] ...") are left alone.
local _, ns = ...
ns.COLOR = "f0c040"

ns.DEFAULTS = {
    enabled = true,
    instanceBubbles = false, -- party and raid chat bubbles off in dungeons and raids (Instance.lua)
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

-- Whether a chat bubble's text is a Questie announcement. The bubble shows the raid
-- marker as its icon ("|T...UI-RaidTargetingIcon_1:0|t Questie: ...").
function ns.IsBubbleAnnouncement(text)
    if type(text) ~= "string" then return false end
    return ns.IsAnnouncement(text) or text:find("^%s*|T[^|]*|t%s*Questie%s?:") ~= nil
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

-- Chat bubbles. The game draws them itself, so the only way to hide one is to hide the
-- frame inside it once its text is set. Bubbles are reused for later messages, so a
-- bubble hidden here is shown again when it carries something else. Bubbles inside
-- dungeons and raids belong to the game and can't be touched (see Instance.lua).
local BUBBLE_EVENTS = {
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_YELL",
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
}
local SCAN_FOR = 0.5 -- seconds after a message: the bubble may get its text a frame later
local hidden = setmetatable({}, { __mode = "k" }) -- bubble contents this addon hid

local function scanBubbles()
    local enabled = ns.settings ~= nil and ns.settings.enabled
    for _, bubble in ipairs(C_ChatBubbles.GetAllChatBubbles(false)) do
        local holder = bubble:GetChildren()
        local text = holder and holder.String and holder.String:GetText()
        if text ~= nil and not (issecretvalue and issecretvalue(text)) then
            if enabled and ns.IsBubbleAnnouncement(text) then
                if holder:IsShown() then holder:Hide(); hidden[holder] = true end
            elseif hidden[holder] then
                holder:Show(); hidden[holder] = nil
            end
        end
    end
end

local scanner = CreateFrame("Frame")
local scanUntil = 0
scanner:Hide()
scanner:SetScript("OnUpdate", function(self)
    pcall(scanBubbles)
    if GetTime() >= scanUntil then self:Hide() end
end)
scanner:SetScript("OnEvent", function()
    scanUntil = GetTime() + SCAN_FOR
    scanner:Show()
end)
for _, event in ipairs(BUBBLE_EVENTS) do scanner:RegisterEvent(event) end
