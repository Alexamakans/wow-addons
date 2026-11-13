local _, ns = ...
-- Records the mailbox: this character's inbox while it is open, mail sent to
-- other characters in the group (recorded on the recipient once it succeeds),
-- and attachments returned to their sender.
local Mail = {}
ns.Mail = Mail

local open = false
local pending

local function recordItem(id, name, quality, icon, link)
    local linkName = link and link:match("%[(.-)%]")
    ns.store:SetItemInfo(id, {
        name = (linkName ~= "" and linkName) or name,
        quality = quality,
        icon = icon,
        link = link,
    })
end

-- Item counts from a read(a) function returning name, itemID, texture, count, quality, canUse, isCurrency.
-- Currency attachments carry a currency ID, not an item ID, so they are skipped.
local function readAttachments(max, read, linkOf, items)
    items = items or {}
    for a = 1, max do
        local name, id, texture, count, quality, _, isCurrency = read(a)
        if id and not isCurrency then
            items[id] = (items[id] or 0) + (count or 1)
            recordItem(id, name, quality, texture, linkOf and linkOf(a))
        end
    end
    return items
end

local function readInbox(i, items)
    return readAttachments(ATTACHMENTS_MAX_RECEIVE or 16,
        function(a) return GetInboxItem(i, a) end,
        function(a) return GetInboxItemLink(i, a) end, items)
end

ns.On("MAIL_SHOW", function() open = true end)
ns.On("MAIL_CLOSED", function() open = false end)

ns.On("MAIL_INBOX_UPDATE", function()
    if not (open and ns.store and ns.guid) then return end
    local items = {}
    for i = 1, GetInboxNumItems() do
        readInbox(i, items)
    end
    ns.store:SetLocation(ns.guid, "mail", items, ns.Now())
end)

hooksecurefunc("SendMail", function(recipient)
    pending = {
        recipient = recipient,
        items = readAttachments(ATTACHMENTS_MAX_SEND or 12, GetSendMailItem),
    }
end)

ns.On("MAIL_SEND_SUCCESS", function()
    local sent = pending
    pending = nil
    if not (sent and ns.store) then return end
    local guid = ns.store:FindByName(sent.recipient, ns.group)
    if guid and guid ~= ns.guid then
        ns.store:AddToLocation(guid, "mail", sent.items, ns.Now())
    end
end)

ns.On("MAIL_FAILED", function() pending = nil end)

hooksecurefunc("ReturnInboxItem", function(i)
    if not ns.store then return end
    local sender = select(3, GetInboxHeaderInfo(i))
    local guid = ns.store:FindByName(sender, ns.group)
    if guid and guid ~= ns.guid then
        ns.store:AddToLocation(guid, "mail", readInbox(i), ns.Now())
    end
end)
