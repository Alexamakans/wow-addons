-- Auction house price capture. A full scan (C_AuctionHouse.ReplicateItems) is
-- started from a Scan button on the auction house window, by /av scan, or
-- automatically when the window opens. Everything it reads is processed in
-- chunks across frames so the client never freezes, and recorded once at the end.
-- Browse results you see while searching are recorded too ("seen" prices).
-- Everything goes in the open auction house's group: yours, or the neutral one.
local _, ns = ...

local Scanner = {}
ns.Scanner = Scanner

local COOLDOWN = 900 -- seconds between full scans
local CHUNK = 500    -- auctions read per frame
local SAVE_CHUNK = 200 -- items summarised per frame
local TIMEOUT = 60   -- seconds a scan may wait on the server
local BATCH = 100    -- items loaded at a time to read their links
local BATCH_TIMEOUT = 10 -- seconds a batch may take; items still unloaded are skipped
local RETRY = 10     -- cooldown left after a scan the server never answered

local button, bar, ticker
local ahOpen = false
-- The group of the open auction house: yours, or the neutral one. nil when closed.
local ahGroup

-- The auctioneer's faction says which auction house this is: nil at a neutral one
-- (Gadgetzan), the faction at a faction one (Undercity). Without an auctioneer
-- unit, assume your faction's.
local function openGroup()
    if UnitExists("npc") and not UnitFactionGroup("npc") then return ns.NeutralGroup() end
    return ns.Group()
end
-- nil when idle; otherwise the running scan:
--   phase "waiting" (replicate requested), "read", "resolve" (loading items), "save"
--   done/total: progress within the phase; since: when the phase began
local scan

local LABELS = {
    read = "Reading auctions",
    resolve = "Loading items",
    save = "Saving",
}

local function setPhase(s, phase, total)
    s.phase, s.done, s.total, s.since = phase, 0, total or 0, GetTime()
end

local function updateBar()
    if not bar then return end
    if not scan then bar:Hide(); return end
    bar:Show()
    if scan.phase == "waiting" then
        bar:SetMinMaxValues(0, TIMEOUT)
        bar:SetValue(0)
        bar.Text:SetText(("Waiting for the server… %ds"):format(GetTime() - scan.since))
        return
    end
    local total = math.max(scan.total, 1)
    bar:SetMinMaxValues(0, total)
    bar:SetValue(math.min(scan.done, total))
    bar.Text:SetText(("%s %s / %s"):format(LABELS[scan.phase],
        BreakUpLargeNumbers(scan.done), BreakUpLargeNumbers(scan.total)))
end

local function remaining()
    local group = ahGroup
    local last = group and ns.db and ns.db:LastScanRequest(group)
    if not last then return 0 end
    return math.max(0, last + COOLDOWN - ns.Now())
end

local function updateButton()
    updateBar()
    if not button then return end
    if scan then
        button:SetText("Scanning…")
        button:Disable()
        return
    end
    local left = remaining()
    if left > 0 then
        button:SetText(("Scan (%d:%02d)"):format(math.floor(left / 60), left % 60))
        button:Disable()
    else
        button:SetText("Scan")
        button:Enable()
    end
end

local function finish()
    scan = nil
    updateButton()
end

-- Runs fn(i) for i = from..to in chunks, one chunk per frame, then done().
-- Stops quietly if the scan was replaced or aborted.
local function chunked(s, from, to, fn, done, size)
    local i = from
    local function step()
        if scan ~= s then return end
        local last = math.min(i + (size or CHUNK) - 1, to)
        for n = i, last do fn(n) end
        i = last + 1
        s.done = i - from
        updateBar()
        if i > to then return done() end
        C_Timer.After(0, step)
    end
    step()
end

-- cutShort: the scan was interrupted (closed or timed out), so the auctions still
-- unlinked were never looked at and the save is partial. A scan that ran to the end
-- is complete even if a few links never loaded.
local function summarize(s, cutShort)
    if scan ~= s then return end
    local partial = false
    if cutShort then
        for _, p in ipairs(s.pending) do
            if not p.done then partial = true; break end
        end
    end
    local keys = {}
    for key in pairs(s.lists) do keys[#keys + 1] = key end
    setPhase(s, "save", #keys)
    updateButton()
    local byKey, any = {}, false
    chunked(s, 1, #keys, function(n)
        local key = keys[n]
        local stats = ns.Stats.Summarize(s.lists[key])
        if stats then byKey[key] = stats; any = true end
    end, function()
        if any then
            local group, now = s.group, ns.Now()
            ns.db:RecordScan(group, byKey, now, partial)
            -- Items the scan did not list have no ladder: "none listed".
            if not partial and ns.settings and ns.settings.keepLadders then
                ns.db:ClearLadders(group)
                for key in pairs(byKey) do ns.db:RecordLadder(group, key, s.lists[key], now) end
            end
            ns.API.Changed()
        end
        finish()
    end, SAVE_CHUNK)
end

-- The item's name from its link ("[Sword of the Bear]"), kept for the search window.
local function addName(key, link)
    local name = link:match("%[(.-)%]")
    if name and not ns.db:Name(key) then ns.db:SetName(key, name) end
end

local function addAuction(s, key, unit, qty)
    local list = s.lists[key]
    if not list then
        list = {}
        s.lists[key] = list
    end
    list[#list + 1] = { unit = unit, qty = qty }
end

-- Weapons and armor are the only items with random suffixes ("of the Bear"), so
-- they are the only ones whose link matters when the client hasn't loaded them.
local function mayHaveSuffix(classID)
    return classID == Enum.ItemClass.Weapon or classID == Enum.ItemClass.Armor
end

-- Second pass: load the weapons and armor whose link was nil, BATCH items at a time,
-- and read their links as soon as a batch is in. Loading them all at once overflows
-- the client's item cache: items it already loaded are dropped again (your bag items
-- too, so their tooltips flash "Retrieving item information"). An item that doesn't
-- load within BATCH_TIMEOUT (some never do on Forever) is skipped.
local function resolve(s)
    local byID, ids = {}, {}
    for _, p in ipairs(s.pending) do
        if not byID[p.itemID] then
            byID[p.itemID] = {}
            ids[#ids + 1] = p.itemID
        end
        table.insert(byID[p.itemID], p)
    end
    if #ids == 0 then return summarize(s) end
    setPhase(s, "resolve", #ids)
    updateButton()

    local function batch(from)
        if scan ~= s or s.phase ~= "resolve" then return end
        if from > #ids then return summarize(s) end
        local to = math.min(from + BATCH - 1, #ids)
        local container = ContinuableContainer:Create()
        for n = from, to do container:AddContinuable(Item:CreateFromItemID(ids[n])) end
        local over = false
        local function link()
            if over then return end
            over = true
            container:Cancel()
            -- A close may already have moved on to saving.
            if scan ~= s or s.phase ~= "resolve" then return end
            for n = from, to do
                for _, p in ipairs(byID[ids[n]]) do
                    local itemLink = C_AuctionHouse.GetReplicateItemLink(p.index)
                    local key = ns.Key.FromLink(itemLink)
                    if key then
                        addName(key, itemLink)
                        addAuction(s, key, p.unit, p.qty)
                    end
                    p.done = true -- linked, or given up on: either way looked at
                end
            end
            s.done = to
            updateBar()
            C_Timer.After(0, function() batch(to + 1) end)
        end
        C_Timer.After(BATCH_TIMEOUT, link)
        container:ContinueOnLoad(link)
    end
    batch(1)
end

-- First pass: read every auction. Bid-only auctions (no buyout) are skipped.
local function read(s)
    local n = C_AuctionHouse.GetNumReplicateItems()
    if not n or n == 0 then return finish() end
    setPhase(s, "read", n)
    chunked(s, 0, n - 1, function(i)
        local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID =
            C_AuctionHouse.GetReplicateItemInfo(i)
        if not buyout or buyout <= 0 or not count or count <= 0 or not itemID then return end
        local unit = math.floor(buyout / count + 0.5)
        local link = C_AuctionHouse.GetReplicateItemLink(i)
        local key = ns.Key.FromLink(link)
        if key then
            addName(key, link)
            addAuction(s, key, unit, count)
            return
        end
        -- Not loaded. Anything but weapons and armor has no suffix, so its ID is its key.
        local classID = select(6, C_Item.GetItemInfoInstant(itemID))
        if not classID then return end -- an item the client doesn't know
        if mayHaveSuffix(classID) then
            s.pending[#s.pending + 1] = { index = i, itemID = itemID, unit = unit, qty = count }
        else
            addAuction(s, ns.Key.Make(itemID), unit, count)
        end
    end, function()
        resolve(s)
    end)
    updateButton()
end

-- The server never sent the auctions (timed out, or the window closed first):
-- nothing was scanned, so only a short cooldown applies before trying again.
local function unanswered(s)
    ns.db:SetLastScanRequest(s.group, ns.Now() - COOLDOWN + RETRY)
    finish()
end

function Scanner:Start()
    if scan or not ahOpen or not ns.db then return end
    local group = ahGroup
    if not group or remaining() > 0 then return end
    scan = { group = group, lists = {}, pending = {} }
    setPhase(scan, "waiting")
    ns.db:SetLastScanRequest(group, ns.Now())
    local s = scan
    C_AuctionHouse.ReplicateItems()
    updateButton()
    -- Give up if the client never answers (resolve has its own timeout).
    C_Timer.After(TIMEOUT, function()
        if scan ~= s then return end
        if s.phase == "waiting" then unanswered(s) end
    end)
end

local function createButton()
    if button or not AuctionHouseFrame then return end
    button = CreateFrame("Button", "AuctionValueScanButton", AuctionHouseFrame, "UIPanelButtonTemplate")
    button:SetSize(100, 22)
    -- Below the window on the right, in line with the Buy/Sell/Auctions tabs.
    button:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "BOTTOMRIGHT", -20, -26)
    button:SetScript("OnClick", function() Scanner:Start() end)
    -- Stay above the window's border (NineSlice, frame level 500), which covers
    -- anything drawn near the window's edges.
    local border = AuctionHouseFrame.NineSlice
    local level = (border and border:GetFrameLevel() or 500) + 10
    button:SetFrameLevel(level)

    -- Progress of a running scan, left of the button.
    bar = CreateFrame("StatusBar", nil, AuctionHouseFrame)
    bar:SetSize(220, 14)
    bar:SetPoint("RIGHT", button, "LEFT", -8, 0)
    bar:SetFrameLevel(level)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(0.2, 0.6, 1)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.6)
    bar.Text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.Text:SetPoint("CENTER")
    -- The waiting timer and the item cache change without events; poll them.
    local elapsed = 0
    bar:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.25 then return end
        elapsed = 0
        updateBar()
    end)
    bar:Hide()
end

-- The price group of the open auction house, or nil when it's closed.
function Scanner.OpenGroup() return ahGroup end

ns.On("AUCTION_HOUSE_SHOW", function()
    ahOpen = true
    ahGroup = openGroup()
    createButton()
    updateButton()
    if ticker then ticker:Cancel() end
    ticker = C_Timer.NewTicker(1, updateButton)
    C_Timer.After(1, function()
        if ahOpen and ns.settings and ns.settings.autoScan then Scanner:Start() end
    end)
end)

-- Replicate data may be gone once the window closes. Before the whole list has
-- been read the scan is dropped quietly (with only a short cooldown if the server
-- hadn't answered yet); after that, what was read is recorded.
ns.On("AUCTION_HOUSE_CLOSED", function()
    ahOpen = false
    ahGroup = nil
    if ticker then ticker:Cancel(); ticker = nil end
    local s = scan
    if s then
        if s.phase == "resolve" then
            summarize(s, true)
        elseif s.phase == "waiting" then
            unanswered(s)
        elseif s.phase ~= "save" then
            finish()
        end
    end
end)

ns.On("REPLICATE_ITEM_LIST_UPDATE", function()
    if scan and scan.phase == "waiting" then read(scan) end
end)

-- Passive capture of the prices shown while browsing.
local function seen(results)
    local group = ahGroup
    if not group or not ns.db or type(results) ~= "table" then return end
    local now = ns.Now()
    local any = false
    for _, r in ipairs(results) do
        if r.minPrice and r.minPrice > 0 and r.itemKey then
            ns.db:RecordSeen(group, ns.Key.Make(r.itemKey.itemID, r.itemKey.itemSuffix),
                r.minPrice, r.totalQuantity, now)
            any = true
        end
    end
    if any then ns.API.Changed() end
end

ns.On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function()
    seen(C_AuctionHouse.GetBrowseResults())
end)
ns.On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function(added)
    seen(added or C_AuctionHouse.GetBrowseResults())
end)

-- Ladders from a search for one item: only when the client has the whole result
-- list, since a partial list would understate what is for sale.
local function keepLadder(key, levels)
    local group = ahGroup
    if not group or not ns.db or not ns.settings or not ns.settings.keepLadders or #levels == 0 then return end
    ns.db:RecordLadder(group, key, levels, ns.Now())
    ns.API.Changed()
end

ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", function(itemID)
    if not itemID or not C_AuctionHouse.HasFullCommoditySearchResults(itemID) then return end
    local levels = {}
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(itemID) do
        local r = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
        if r and r.unitPrice and r.quantity and r.quantity > 0 then
            levels[#levels + 1] = { unit = r.unitPrice, qty = r.quantity }
        end
    end
    keepLadder(ns.Key.Make(itemID), levels)
end)

ns.On("ITEM_SEARCH_RESULTS_UPDATED", function(itemKey)
    if type(itemKey) ~= "table" or not C_AuctionHouse.HasFullItemSearchResults(itemKey) then return end
    local levels = {}
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(itemKey) do
        local r = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
        if r and r.buyoutAmount and r.buyoutAmount > 0 and r.quantity and r.quantity > 0 then
            levels[#levels + 1] = { unit = r.buyoutAmount / r.quantity, qty = r.quantity }
        end
    end
    keepLadder(ns.Key.Make(itemKey.itemID, itemKey.itemSuffix), levels)
end)
