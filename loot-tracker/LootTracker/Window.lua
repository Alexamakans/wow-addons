-- The loot window (/lt). Left: every source you have looted, highest value first, or
-- the best matches for the search (a source matches by its name or by any item it gave;
-- an item match is shown on the row with its drop chance there). Right: the chosen
-- source's loot: how often, how many, the chance per loot, and the value.
-- Buttons switch between this character and all of them, and all time and this session,
-- pick the price source, and filter (a menu of the auction house's own categories,
-- AHTree.lua, plus quality, source kind and money).
local _, ns = ...
local Window = {}
ns.Window = Window

local LEFT_W, RIGHT_W = 396, 480
local WIDTH = LEFT_W + RIGHT_W + 26
local VISIBLE_ROWS, ROW_HEIGHT, ICON_SIZE = 23, 22, 18
local HEIGHT = 86 + VISIBLE_ROWS * ROW_HEIGHT + 34

local frame, searchBox, sourceBox, itemBox
local selected -- source key shown on the right

local function itemID(itemKey) return tonumber(itemKey:match("^(%d+)")) end

local function itemName(itemKey)
    return ns.ItemName(itemID(itemKey), function() Window:Refresh() end)
end

local function itemLabel(itemKey)
    return itemName(itemKey) or ("item " .. itemKey)
end

-- A source's label: saved name, else what the key says.
function Window.SourceName(key)
    local name = ns.store:Name(key) or ns.session:Name(key)
    local npcID = ns.Source.NpcID(key)
    if not name and npcID then name = ns.NpcName(npcID) end
    if not name then
        local item = key:match("^item:(%d+)$")
        if item then name = ns.ItemName(tonumber(item), function() Window:Refresh() end) end
    end
    if not name then
        local zone = key:match("^fish:(.*)$")
        if zone then name = "Fishing: " .. zone end
    end
    if not name then
        -- Dungeons and raids hide NPC names from addons: say where it was looted.
        local id = npcID or tonumber(key:match("^obj:(%d+)$"))
        local where = ns.store:Where(key) or ns.session:Where(key)
            or (npcID and (ns.store:Where("npc:" .. npcID) or ns.session:Where("npc:" .. npcID)))
        if id and where then
            name = ("%s: %s %d"):format(where, npcID and "mob" or "object", id)
        end
    end
    name = name or key
    local spellID = ns.Source.SpellID(key)
    if spellID then
        local spell = C_Spell.GetSpellName(spellID) or ("spell " .. spellID)
        name = ("%s (%s)"):format(name, spell)
    end
    return name
end

-- "Dropped <money>   You got <money>", labels in gold.
local LABEL = "|cffffd100%s|r %s"
local function dropGot(dropped, got)
    return LABEL:format("Dropped", ns.MoneyText(dropped)) .. "      " .. LABEL:format("You got", ns.MoneyText(got))
end

local function view()
    local store = ns.settings.sessionOnly and ns.session or ns.store
    local char = not ns.settings.allCharacters and ns.PlayerFullName() or nil
    return store:Sources(char)
end

-- Filters --------------------------------------------------------------------

local QUALITY_NAMES = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }

-- { path, quality } for an item, for ItemFilter; cached until the next refresh.
local infoCache = {}
local function itemInfo(itemKey)
    local info = infoCache[itemKey]
    if info then return info end
    local id = itemID(itemKey)
    local classID, subclassID = select(6, C_Item.GetItemInfoInstant(id))
    local invType = classID and C_Item.GetItemInventoryTypeByID(id)
    info = {
        path = ns.itemTree:Path(classID, subclassID, invType),
        quality = ns.store:Quality(id) or C_Item.GetItemQualityByID(id),
    }
    if info.path then infoCache[itemKey] = info end
    return info
end
Window.ItemInfo = itemInfo -- the bar filters with it too

-- A tree node's label, named as the AH names it (see AHTree.lua's labels).
local function nodeName(id)
    local node = ns.itemTree:Node(id)
    local label = node and node.label
    local name
    if not label then
        local c = tonumber(id:match("^other/c(%d+)$"))
        name = c and C_Item.GetItemClassInfo(c)
    elseif label[1] == "text" then name = _G[label[2]] or label[3]
    elseif label[1] == "class" then name = C_Item.GetItemClassInfo(label[2])
    elseif label[1] == "sub" then name = C_Item.GetItemSubClassInfo(label[2], label[3])
    elseif label[1] == "slot" then name = C_Item.GetItemInventorySlotInfo(label[2]) end
    if not name or name == "" then name = id end
    return name
end

-- Paths of looted items, for categories the generated tree lacks.
local function lootedNodes(sources)
    local nodes = {}
    for _, s in pairs(sources) do
        for itemKey in pairs(s.items) do
            local path = itemInfo(itemKey).path
            if path then nodes[#nodes + 1] = path[#path] end
        end
    end
    table.sort(nodes)
    return nodes
end

local function showFilterMenu(owner)
    local f, IF = ns.filter, ns.ItemFilter
    local roots, kids = IF.Tree(ns.itemTree:Ids(), lootedNodes(view()))
    local function changed() Window:Refresh() end

    local function addNode(parent, node)
        local label = nodeName(node)
        if IF.Mixed(f, node) then label = label .. " |cff999999(partly)|r" end
        local box = parent:CreateCheckbox(label,
            function() return IF.Shows(f, node) end,
            function() IF.Toggle(f, node); changed() end)
        for _, child in ipairs(kids[node] or {}) do addNode(box, child) end
    end

    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("Item types")
        for _, node in ipairs(roots) do addNode(root, node) end
        root:CreateDivider()
        local quality = root:CreateButton("Quality")
        for q = 0, #QUALITY_NAMES do
            local color = ITEM_QUALITY_COLORS[q]
            local name = QUALITY_NAMES[q]
            if color and color.hex then name = color.hex .. name .. "|r" end
            quality:CreateCheckbox(name,
                function() return not f.quality[q] end,
                function() f.quality[q] = not f.quality[q] or nil; changed() end)
        end
        local kinds = root:CreateButton("Sources")
        for _, k in ipairs(IF.KINDS) do
            kinds:CreateCheckbox(k[2],
                function() return not f.kinds[k[1]] end,
                function() f.kinds[k[1]] = not f.kinds[k[1]] or nil; changed() end)
        end
        root:CreateCheckbox("Money",
            function() return not f.money end,
            function() f.money = not f.money or nil; changed() end)
        root:CreateDivider()
        root:CreateButton("Show everything", function() IF.Reset(f); changed() end)
    end)
end

local function priceLabel()
    for _, c in ipairs(ns.Price.SELL_SOURCES) do
        if c[1] == ns.settings.sellSource then
            local best = c[1] ~= "vendor" and ns.settings.vendorWhenHigher
            return "Price: " .. c[2] .. (best and "+V" or "")
        end
    end
    return "Price"
end

local function showPriceMenu(owner)
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("Sell price")
        for _, c in ipairs(ns.Price.SELL_SOURCES) do
            root:CreateRadio(c[2],
                function() return ns.settings.sellSource == c[1] end,
                function()
                    ns.settings.sellSource = c[1]
                    Window:Refresh()
                end)
        end
        root:CreateDivider()
        local function notVendor() return ns.settings.sellSource ~= "vendor" end
        root:CreateCheckbox("Use vendor when higher",
            function() return ns.settings.vendorWhenHigher end,
            function()
                ns.settings.vendorWhenHigher = not ns.settings.vendorWhenHigher
                Window:Refresh()
            end):SetEnabled(notVendor)
        root:CreateCheckbox("Take off the AH cut",
            function() return ns.settings.ahCut end,
            function()
                ns.settings.ahCut = not ns.settings.ahCut
                Window:Refresh()
            end):SetEnabled(notVendor)
        if not ns.HasAuction() then
            root:CreateTitle("|cff999999AuctionValue isn't loaded: vendor prices only|r")
        end
    end)
end

local function pct(x)
    if x >= 0.995 then return "100%" end
    if x >= 0.1 then return ("%.0f%%"):format(x * 100) end
    if x >= 0.01 then return ("%.1f%%"):format(x * 100) end
    return ("%.2f%%"):format(x * 100)
end

-- Rows -----------------------------------------------------------------------

local function showSourceTooltip(row)
    local d = row.data
    local s = d.source
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(d.name)
    GameTooltip:AddDoubleLine("Looted", ("%d time%s"):format(s.loots, s.loots == 1 and "" or "s"), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddDoubleLine("Value", ns.MoneyText(d.value), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddDoubleLine("Per loot", ns.MoneyText(d.value / s.loots), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddDoubleLine("You got", ns.MoneyText(d.mine), 1, 0.82, 0, 1, 1, 1)
    if s.copper > 0 then GameTooltip:AddDoubleLine("Money", ns.MoneyText(s.copper), 1, 0.82, 0, 1, 1, 1) end
    if s.first then GameTooltip:AddDoubleLine("First", ns.Ago(GetServerTime() - s.first), 1, 0.82, 0, 1, 1, 1) end
    if s.last then GameTooltip:AddDoubleLine("Last", ns.Ago(GetServerTime() - s.last), 1, 0.82, 0, 1, 1, 1) end
    GameTooltip:AddLine("Right-click to forget this source.", 0.5, 0.8, 1)
    GameTooltip:Show()
end

local function forget(key)
    local char = not ns.settings.allCharacters and ns.PlayerFullName() or nil
    ns.Confirm(("Forget all loot from %s%s?"):format(Window.SourceName(key),
        char and " for this character" or " for every character"), function()
        ns.store:Forget(char, key)
        ns.session:Forget(char, key)
        if selected == key then selected = nil end
        Window:Refresh()
    end)
end

local function forgetItem(key, itemKey)
    local char = not ns.settings.allCharacters and ns.PlayerFullName() or nil
    ns.Confirm(("Remove %s from the drops of %s%s?"):format(itemLabel(itemKey), Window.SourceName(key),
        char and " for this character" or " for every character"), function()
        ns.store:ForgetItem(char, key, itemKey)
        ns.session:ForgetItem(char, key, itemKey)
        Window:Refresh()
    end)
end

local function buildRow(row)
    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetSize(ICON_SIZE, ICON_SIZE)
    row.Icon:SetPoint("LEFT", 4, 0)
    row.Right = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Right:SetPoint("RIGHT", -6, 0)
    row.Right:SetJustifyH("RIGHT")
    row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)
    row.Name:SetPoint("RIGHT", row.Right, "LEFT", -6, 0)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)
    row.Selected = row:CreateTexture(nil, "BACKGROUND")
    row.Selected:SetAllPoints()
    row.Selected:SetColorTexture(1, 0.82, 0, 0.12)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function initSourceRow(row, d)
    if not row.Icon then buildRow(row) end
    row.data = d
    row.Icon:Hide()
    row.Name:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.Name:SetTextColor(1, 0.82, 0)
    local text = d.name
    if d.match then
        local it = d.source.items[d.match]
        text = ("%s |cffbbbbbb— %s %s|r"):format(d.name, itemLabel(d.match), pct(it.k / d.source.loots))
    end
    row.Name:SetText(text)
    row.Right:SetText(("|cff999999%dx · |r%s"):format(d.source.loots, ns.MoneyText(d.value)))
    row.Selected:SetShown(d.key == selected)
    row:SetScript("OnEnter", showSourceTooltip)
    row:SetScript("OnClick", function(_, button)
        if button == "RightButton" then return forget(d.key) end
        selected = d.key
        Window:Refresh()
    end)
end

local function initItemRow(row, d)
    if not row.Icon then buildRow(row) end
    row.data = d
    row.Selected:Hide()
    row.Name:SetPoint("LEFT", row.Icon, "RIGHT", 6, 0)
    if d.money then
        row.Icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
        row.Name:SetTextColor(1, 1, 1)
        row.Name:SetText("Money")
        row.Right:SetText(("|cff999999avg %s · |r%s"):format(ns.MoneyText(d.money / d.loots), ns.MoneyText(d.money)))
        row:SetScript("OnEnter", nil)
    else
        local id = itemID(d.itemKey)
        row.Icon:SetTexture(C_Item.GetItemIconByID(id))
        local color = ITEM_QUALITY_COLORS[C_Item.GetItemQualityByID(id) or 1]
        if color then row.Name:SetTextColor(color.r, color.g, color.b) else row.Name:SetTextColor(1, 1, 1) end
        local got = ""
        if (d.it.g or 0) ~= d.it.n then got = (" |cff999999(got %d)|r"):format(d.it.g or 0) end
        row.Name:SetText(("%s |cff999999x%d|r%s"):format(itemLabel(d.itemKey), d.it.n, got))
        row.Right:SetText(("|cff999999%s · |r%s"):format(pct(d.it.k / d.loots), ns.MoneyText(d.value)))
        row:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(id)
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine("Dropped", ("%d of %d loots (%s)"):format(d.it.k, d.loots, pct(d.it.k / d.loots)),
                1, 0.82, 0, 1, 1, 1)
            GameTooltip:AddDoubleLine("Total", ("%d, %s"):format(d.it.n, ns.MoneyText(d.value)), 1, 0.82, 0, 1, 1, 1)
            GameTooltip:AddDoubleLine("You got", ("%d, %s"):format(d.it.g or 0, ns.MoneyText((d.it.g or 0) * (d.each or 0))),
                1, 0.82, 0, 1, 1, 1)
            GameTooltip:AddDoubleLine("Each", ns.MoneyText(d.each or 0), 1, 0.82, 0, 1, 1, 1)
            GameTooltip:AddLine("Right-click to remove this drop from the source.", 0.5, 0.8, 1)
            GameTooltip:Show()
        end)
    end
    row:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            if d.itemKey and selected then forgetItem(selected, d.itemKey) end
            return
        end
        if d.itemKey then
            local _, link = C_Item.GetItemInfo(itemID(d.itemKey))
            if link then HandleModifiedItemClick(link) end
        end
    end)
end

-- Frame ----------------------------------------------------------------------

local function toggleButton(label, setting, x)
    local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    b:SetSize(120, 22)
    b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", x, -29)
    b.Update = function() b:SetText(label[ns.settings[setting] and 2 or 1]) end
    b:SetScript("OnClick", function()
        ns.settings[setting] = not ns.settings[setting]
        b.Update()
        Window:Refresh()
    end)
    b.Update()
    return b
end

local function create()
    frame = ns.NewWindow({ name = "LootTrackerFrame", width = WIDTH, height = HEIGHT, save = "window" })

    searchBox = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
    searchBox:SetSize(LEFT_W - 120, 20)
    searchBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -30)
    searchBox:SetAutoFocus(false)
    searchBox:HookScript("OnTextChanged", function() Window:Refresh() end)

    frame.Filter = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.Filter:SetSize(96, 22)
    frame.Filter:SetPoint("LEFT", searchBox, "RIGHT", 6, 0)
    frame.Filter:SetText("Filter")
    frame.Filter:SetScript("OnClick", showFilterMenu)
    frame.Price = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.Price:SetSize(150, 22)
    frame.Price:SetPoint("LEFT", frame.Filter, "RIGHT", 4, 0)
    frame.Price:SetScript("OnClick", showPriceMenu)

    frame.Chars = toggleButton({ "This character", "All characters" }, "allCharacters", -10)
    frame.Time = toggleButton({ "All time", "This session" }, "sessionOnly", -134)

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -56)
    frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", 6 + LEFT_W, 28)
    sourceBox = ns.ScrollList(frame.Inset, { extent = ROW_HEIGHT, init = initSourceRow })

    frame.Right = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    frame.Right:SetPoint("TOPLEFT", frame.Inset, "TOPRIGHT", 8, -40)
    frame.Right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 28)
    itemBox = ns.ScrollList(frame.Right, { extent = ROW_HEIGHT, init = initItemRow })

    frame.Title2 = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    frame.Title2:SetPoint("TOPLEFT", frame.Inset, "TOPRIGHT", 12, -2)
    frame.Title2:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
    frame.Title2:SetJustifyH("LEFT")
    frame.Title2:SetWordWrap(false)
    frame.Summary = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.Summary:SetPoint("TOPLEFT", frame.Title2, "BOTTOMLEFT", 0, -4)
    frame.Summary:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
    frame.Summary:SetJustifyH("LEFT")

    frame.Empty = frame.Inset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.Empty:SetPoint("CENTER")
    frame.Empty:SetWidth(LEFT_W - 40)

    frame.Footer = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.Footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 9)
    frame.Footer:SetJustifyH("LEFT")
    frame.FooterRight = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.FooterRight:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 9)
    frame.FooterRight:SetJustifyH("RIGHT")
    frame.Footer:SetPoint("RIGHT", frame.FooterRight, "LEFT", -12, 0)

    frame:SetScript("OnShow", function()
        frame.Chars.Update()
        frame.Time.Update()
        Window:Refresh()
    end)
end

local function refreshDetails(sources, valueOf)
    local s = selected and sources[selected]
    local rows = {}
    if not s then
        frame.Title2:SetText("")
        frame.Summary:SetText("Pick a source on the left.")
    else
        local value = ns.Store.Value(s, valueOf)
        local mine = ns.Store.Value(s, valueOf, true)
        frame.Title2:SetText(Window.SourceName(selected))
        -- Per loot is in the source's tooltip; there's no room for it here.
        frame.Summary:SetText(("%s      |cff999999looted %s|r"):format(dropGot(value, mine),
            s.loots == 1 and "once" or BreakUpLargeNumbers(s.loots) .. " times"))
        for itemKey, it in pairs(s.items) do
            local each = valueOf(itemKey) or 0
            rows[#rows + 1] = { itemKey = itemKey, it = it, loots = s.loots, each = each, value = each * it.n }
        end
        table.sort(rows, function(a, b)
            if a.value ~= b.value then return a.value > b.value end
            return a.it.n > b.it.n
        end)
        if s.copper > 0 then table.insert(rows, 1, { money = s.copper, loots = s.loots }) end
    end
    itemBox:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
end

function Window:Refresh()
    if not (frame and frame:IsShown()) then return end
    wipe(infoCache)
    local filtered = ns.ItemFilter.Active(ns.filter)
    local sources = ns.ItemFilter.Apply(ns.filter, view(), itemInfo)
    frame.Filter:SetText(filtered and "|cff40ff40Filter *|r" or "Filter")
    frame.Price:SetText(priceLabel())
    local cache = {}
    local function valueOf(itemKey)
        local v = cache[itemKey]
        if v == nil then
            v = ns.Value(itemKey) or 0
            cache[itemKey] = v
        end
        return v
    end
    local query = searchBox:GetText()
    local rows = ns.Store.List(sources, query, Window.SourceName, itemName, valueOf)
    if (not selected or not sources[selected]) and rows[1] then selected = rows[1].key end
    sourceBox:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)

    if #rows == 0 then
        frame.Empty:SetText(query:match("%S") and "No source or item matches that."
            or filtered and "Nothing left after the filters."
            or "Nothing looted yet. Every loot window you open is recorded.")
    end
    frame.Empty:SetShown(#rows == 0)
    refreshDetails(sources, valueOf)

    local total, mine, loots = 0, 0, 0
    for _, s in pairs(sources) do
        total = total + ns.Store.Value(s, valueOf)
        mine = mine + ns.Store.Value(s, valueOf, true)
        loots = loots + s.loots
    end
    local priced = ns.HasAuction() and "" or " |cff999999(AuctionValue not loaded: vendor prices)|r"
    frame.Footer:SetText(dropGot(total, mine))
    frame.FooterRight:SetText(("%s|cff999999%s loot%s|r%s"):format(filtered and "|cff40ff40Filtered|r  " or "",
        BreakUpLargeNumbers(loots), loots == 1 and "" or "s", priced))
end

function Window:Toggle()
    if not frame then create() end
    frame:SetShown(not frame:IsShown())
end

function Window:Search(query)
    if not frame then create() end
    frame:Show()
    searchBox:SetText(query or "")
    selected = nil
    self:Refresh()
end
