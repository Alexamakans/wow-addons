-- Outgoing queue and incoming addon messages, over the guild channel and Battle.net.
-- Channels: "GUILD" (target nil: every guild message is a broadcast) and "BNET"
-- (target: a friend's gameAccountID).
local _, ns = ...
local Transport = {}
ns.Transport = Transport

-- Game adapters ------------------------------------------------------------------
-- Each one holds an assumption about the client.

-- unverified on Forever (plan Task 0): CHAT_MSG_ADDON's guild `sender` isn't used.
-- Identity is the decoded owner ID and guild replies are broadcasts, so a guild
-- message has no reply target.
local function guildReplyTarget(_sender)
    return nil
end

-- unverified on Forever (plan Task 0): BN_CHAT_MSG_ADDON's `senderID` is the sender's
-- gameAccountID, the one C_BattleNet.SendGameData replies to.
local function bnetReplyTarget(senderID)
    return senderID
end

-- unverified on Forever (plan Task 0): a friend's game account is in Forever when
-- it is a WoW client on our project ID (as Camelot's FriendsFrame.lua tests it).
local function isForeverAccount(g)
    return type(g) == "table" and g.isOnline == true and g.gameAccountID ~= nil
        and g.clientProgram == (BNET_CLIENT_WOW or "WoW") and g.wowProjectID == WOW_PROJECT_ID
end

-- unverified on Forever: gameAccountInfo.factionName ("Alliance"/"Horde", documented,
-- nilable, no Blizzard caller). An opposite-faction friend's list is about our own
-- faction, so it's neither sent nor taken. Unknown faction: allowed (as before lists
-- were per faction). Rulesets aren't checked: realm IDs differ across connected realms.
function Transport.SameFaction(g)
    local theirs, mine = type(g) == "table" and g.factionName, UnitFactionGroup("player")
    if type(theirs) ~= "string" or theirs == "" or ns.IsSecret(theirs) or not mine then return true end
    return theirs == mine
end

local function senderFaction(senderID)
    local get = C_BattleNet and C_BattleNet.GetGameAccountInfoByID
    if not get or senderID == nil then return true end
    local ok, g = pcall(get, senderID)
    return not ok or Transport.SameFaction(g)
end

-- unverified on Forever (plan Task 0): sending game data to a friend's game account.
local function sendBNet(gameAccountID, prefix, msg)
    if C_BattleNet and C_BattleNet.SendGameData then
        return C_BattleNet.SendGameData(gameAccountID, prefix, msg)
    end
    return BNSendGameData(gameAccountID, prefix, msg)
end

-- Documented as C_ChatInfo.InChatMessagingLockdown; no global of that name in the UI source.
local function inLockdown()
    local f = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown or InChatMessagingLockdown
    return f ~= nil and f() and true or false
end

-- Queue --------------------------------------------------------------------------

local BURST, RATE, TICK = 4, 1, 0.2
-- Enum.SendAddonMessageResult: AddonMessageThrottle, ChannelThrottle.
local THROTTLED = { [3] = true, [8] = true }

local queue = {}   -- { channel, target, msg, high, seq, expiresAt }
local buckets = {} -- channel:target -> { tokens, at }
local seq = 0

-- priority "high" (H, Q, A, D, S) goes before "low" (F). expiresAt: GetTime() after
-- which a still-queued item is dropped.
function Transport:Send(channel, target, msg, priority, expiresAt)
    seq = seq + 1
    queue[#queue + 1] = { channel = channel, target = target, msg = msg,
        high = priority ~= "low", seq = seq, expiresAt = expiresAt }
end

local function bucket(key, now)
    local b = buckets[key]
    if not b then
        b = { tokens = BURST, at = now }
        buckets[key] = b
    end
    b.tokens = math.min(BURST, b.tokens + (now - b.at) * RATE)
    b.at = now
    return b
end

local function deliver(item)
    if item.channel == "GUILD" then
        return C_ChatInfo.SendAddonMessage(ns.Codec.PREFIX, item.msg, "GUILD")
    end
    return sendBNet(item.target, ns.Codec.PREFIX, item.msg)
end

local function byPriority(a, b)
    if a.high ~= b.high then return a.high end
    return a.seq < b.seq
end

-- Sends what each channel+target's bucket allows. A throttled item stays first;
-- one that errors (no send function, a message the client refuses) is dropped.
function Transport:Pump()
    if #queue == 0 or inLockdown() then return end
    local now = GetTime()
    table.sort(queue, byPriority)
    local keep, blocked = {}, {}
    for _, item in ipairs(queue) do
        local key = item.channel .. ":" .. tostring(item.target)
        if item.expiresAt and now >= item.expiresAt then
            -- too old to be worth sending
        elseif blocked[key] then
            keep[#keep + 1] = item
        else
            local b = bucket(key, now)
            if b.tokens < 1 then
                blocked[key] = true
                keep[#keep + 1] = item
            else
                local ok, result = pcall(deliver, item)
                if ok and THROTTLED[result] then
                    blocked[key] = true
                    keep[#keep + 1] = item
                else
                    if not ok then ns.Debug("send failed: " .. tostring(result)) end
                    b.tokens = b.tokens - 1
                end
            end
        end
    end
    queue = keep
end

local ticker
function Transport:Start()
    if not ticker then ticker = C_Timer.NewTicker(TICK, function() Transport:Pump() end) or true end
end

-- Targets and receiving ----------------------------------------------------------

-- gameAccountIDs of online Battle.net friends who are in Forever.
function Transport:BNetTargets()
    local out = {}
    local n = BNGetNumFriends and BNGetNumFriends()
    if type(n) ~= "number" then return out end
    for i = 1, n do
        local info = C_BattleNet.GetFriendAccountInfo(i)
        local g = type(info) == "table" and info.gameAccountInfo
        if isForeverAccount(g) and Transport.SameFaction(g) then out[#out + 1] = g.gameAccountID end
    end
    return out
end

local function ours(prefix, text)
    return prefix == ns.Codec.PREFIX and type(text) == "string" and not ns.IsSecret(text)
end

-- fn(msg, channel, target) for every KOS1 message from the guild or a friend.
function Transport:OnReceive(fn)
    C_ChatInfo.RegisterAddonMessagePrefix(ns.Codec.PREFIX)
    ns.On("CHAT_MSG_ADDON", function(prefix, text, chatType, sender)
        if ours(prefix, text) and chatType == "GUILD" then
            fn(text, "GUILD", guildReplyTarget(sender))
        end
    end)
    ns.On("BN_CHAT_MSG_ADDON", function(prefix, text, _, senderID)
        if ours(prefix, text) and senderFaction(senderID) then fn(text, "BNET", bnetReplyTarget(senderID)) end
    end)
end
