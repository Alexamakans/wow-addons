-- The gold per hour bar: what this farming session has earned (money taken plus the
-- items you received, at the window's prices and through its Filter), per hour of the
-- bar's clock (Clock.lua), the same with every item sold to a vendor, and free bag
-- space. Its loot is its own store (ns.bar), so
-- Reset leaves the window's "This session" alone. Shown with /lt bar or the option.
local _, ns = ...
local Bar = {}
ns.Bar = Bar

local BAGS = { 0, 1, 2, 3, 4 }
local TICK = 5 -- seconds between clock refreshes while shown

-- The value of the sources' money and the items you received, valueOf(itemKey) each.
function Bar.Value(sources, valueOf)
    local total = 0
    for _, s in pairs(sources) do total = total + ns.Store.Value(s, valueOf, true) end
    return total
end

-- The colour of the free bag count: red when full, orange when nearly, else nil.
function Bar.BagColor(free)
    if free <= 0 then return "ff4040" end
    if free <= 5 then return "ff9900" end
    return nil
end

local function freeSlots()
    local free = 0
    for _, bag in ipairs(BAGS) do
        local n, family = C_Container.GetContainerNumFreeSlots(bag)
        if family == 0 and not ns.IsSecret(n) then free = free + (n or 0) end
    end
    return free
end

-- "42m", "1h 05m"
local function duration(seconds)
    local m = math.floor(seconds / 60)
    if m < 60 then return m .. "m" end
    return ("%dh %02dm"):format(math.floor(m / 60), m % 60)
end

local LABEL = "|cffffd100%s|r %s"
local NONE = "|cff999999-|r"

-- A row's two cells, per hour and session total, or why there is none yet. value nil: a
-- row that doesn't apply. money(copper) formats copper.
function Bar.Cells(value, seconds, money)
    if not value or value <= 0 then return NONE, NONE end
    local rate = ns.Clock.Rate(value, seconds)
    return rate and money(rate) or "|cff999999after 1m|r", money(value)
end

local frame, ticker
local WIDTH, HEIGHT = 300, 80
local RATE_RIGHT, TOTAL_RIGHT = 185, 290 -- right edges of the two columns

-- Text whose right edge is x from the frame's left, y its middle from the top.
local function cell(font, x, y, text)
    local t = frame:CreateFontString(nil, "OVERLAY", font)
    t:SetPoint("RIGHT", frame, "TOPLEFT", x, y)
    t:SetJustifyH("RIGHT")
    if text then t:SetText(text) end
    return t
end

-- A labelled row of the table: { Rate, Total }.
local function tableRow(label, y)
    local name = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    name:SetPoint("LEFT", frame, "TOPLEFT", 10, y)
    name:SetText(label)
    return { Rate = cell("GameFontHighlight", RATE_RIGHT, y), Total = cell("GameFontHighlight", TOTAL_RIGHT, y) }
end

-- A small icon button with a tooltip, like the stopwatch's.
local function iconButton(parent, texture, tip, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(20, 20)
    b:SetNormalTexture(texture)
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.tip or tip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function create()
    -- Not ns.NewWindow: a one-line HUD wants no title bar. Moved in Edit Mode.
    frame = CreateFrame("Frame", nil, UIParent, "TooltipBackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("MEDIUM")
    ns.EditMode.Add(frame, { label = "Gold per hour", save = "bar" })

    -- Its close button turns the bar off (hiding at logout mustn't).
    frame.Close = CreateFrame("Button", nil, frame, "UIPanelCloseButtonNoScripts")
    frame.Close:SetSize(20, 20)
    frame.Close:SetPoint("TOPRIGHT", -4, -4)
    frame.Close:SetScript("OnClick", function() Bar:SetShown(false) end)
    frame.Reset = iconButton(frame, "Interface\\TimeManager\\ResetButton", "Reset", function()
        ns.Confirm("Start the gold per hour count over?", function()
            ns.BarReset()
            Bar:Refresh()
        end)
    end)
    frame.Reset:SetPoint("RIGHT", frame.Close, "LEFT", -2, 0)
    frame.Pause = iconButton(frame, "Interface\\TimeManager\\PauseButton", "Pause", function()
        local clock = ns.bar.clock
        if clock:Counting() then clock:Pause(GetTime()) else clock:Resume(GetTime()) end
        Bar:Refresh()
    end)
    frame.Pause:SetPoint("RIGHT", frame.Reset, "LEFT", 2, 0)

    frame.Time = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.Time:SetPoint("LEFT", frame, "TOPLEFT", 10, -14)
    frame.Bags = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.Bags:SetPoint("LEFT", frame.Time, "RIGHT", 12, 0)

    cell("GameFontDisableSmall", RATE_RIGHT, -32, "Per hour")
    cell("GameFontDisableSmall", TOTAL_RIGHT, -32, "Session")
    frame.Auction = tableRow("Auction", -47)
    frame.Vendor = tableRow("Vendor", -64)

    frame:SetScript("OnShow", function()
        ticker = C_Timer.NewTicker(TICK, function() Bar:Refresh() end)
        Bar:Refresh()
    end)
    frame:SetScript("OnHide", function()
        if ticker then ticker:Cancel() end
        ticker = nil
    end)
end

function Bar:Refresh()
    if not ns.bar then return end
    local clock = ns.bar.clock
    clock:Tick(GetTime())
    if not (frame and frame:IsShown()) then return end
    local cache = {}
    local function valueOf(itemKey)
        local v = cache[itemKey]
        if v == nil then
            v = ns.Value(itemKey) or 0
            cache[itemKey] = v
        end
        return v
    end
    local sources = ns.ItemFilter.Apply(ns.filter, ns.bar.store:Sources(ns.PlayerFullName()), ns.Window.ItemInfo)
    local seconds = clock:Seconds()
    local money = function(c) return ns.MoneyText(c, true) end
    -- Without auction prices the first row would only repeat the vendor's.
    local auction = ns.HasAuction() and ns.settings.sellSource ~= "vendor" and Bar.Value(sources, valueOf) or nil
    local function fill(row, value)
        local rate, total = Bar.Cells(value, seconds, money)
        row.Rate:SetText(rate)
        row.Total:SetText(total)
    end
    fill(frame.Auction, auction)
    fill(frame.Vendor, Bar.Value(sources, ns.VendorValue))
    local counting = clock:Counting()
    frame.Time:SetText(LABEL:format("Time", counting and duration(seconds)
        or ("|cff999999%s, paused|r"):format(duration(seconds))))
    local free = freeSlots()
    local color = Bar.BagColor(free)
    local bags = ("%d free"):format(free)
    if color then bags = ("|cff%s%s|r"):format(color, bags) end
    frame.Bags:SetText(LABEL:format("Bags", bags))
    if counting then
        frame.Pause:SetNormalTexture("Interface\\TimeManager\\PauseButton")
        frame.Pause.tip = "Pause"
    else
        frame.Pause:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
        frame.Pause.tip = "Resume"
    end
end

function Bar:SetShown(show)
    ns.settings.showBar = show
    if show and not frame then create() end
    if frame then frame:SetShown(show) end
end

function Bar:Toggle()
    self:SetShown(not (frame and frame:IsShown()))
end

ns.OnLoaded(function()
    if ns.settings.showBar then Bar:SetShown(true) end
end)
ns.On("BAG_UPDATE_DELAYED", function() Bar:Refresh() end)
ns.On("PLAYER_LOGOUT", function() if ns.bar then ns.bar.clock:Tick(GetTime()) end end)
