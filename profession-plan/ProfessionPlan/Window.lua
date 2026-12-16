-- The window (/pp): a profession picker and two tabs.
--   Level: the cheapest route from one skill to another (Plan.Route), step by step.
--   Make money: each recipe's profit per craft and how many are listed (Money.Rows).
-- Laid out like AuctionValue's window.
local _, ns = ...
local Window = {}
ns.Window = Window

local WIDTH, VISIBLE_ROWS = 1090, 20 -- room for the Level tab's Total cost, Sold at and Crafted value
local ROW_HEIGHT, ICON_SIZE = 22, 18
local TOP = 92 -- the inset starts this far below the frame's top
local HEADER = 20 -- the column headings at the top of the inset
local LEFT = 62 -- controls start right of the portrait
local HEIGHT = TOP + HEADER + VISIBLE_ROWS * ROW_HEIGHT + 8 + 30
local RANGE_W, MONEY_W, LISTED_W, QUEUE_W, SOURCE_W = 84, 110, 76, 52, 90
local GREY, RED, GREEN, YELLOW = "|cff808080", "|cffff4040", "|cff40ff40", "|cffffd100"
local COLORS = { orange = "|cffff8040", yellow = "|cffffff00", green = "|cff40c040", grey = "|cff808080" }

local frame, scrollBox, profDropdown, fromBox, toBox, sourcesDropdown, minDropdown, knownCheck, aboveCheck
local excludedButton, lockCheck, reset, headings
local lastRoute -- the route last planned live, with its from and to, for Lock
local lockedPlan, usable, profIcon
local TABS = { { key = "level", label = "Level up" }, { key = "money", label = "Make money" } }
-- Portraits for professions this character hasn't learned (GetProfessionInfo has the rest).
local ICONS = {
    [171] = "Interface\\Icons\\Trade_Alchemy", [164] = "Interface\\Icons\\Trade_BlackSmithing",
    [185] = "Interface\\Icons\\INV_Misc_Food_15", [333] = "Interface\\Icons\\Trade_Engraving",
    [202] = "Interface\\Icons\\Trade_Engineering", [129] = "Interface\\Icons\\Spell_Holy_SealOfSacrifice",
    [165] = "Interface\\Icons\\Trade_LeatherWorking", [197] = "Interface\\Icons\\Trade_Tailoring",
}
-- Session state: the open tab and profession, and skill boxes the user typed into.
local state = { tab = "level", prof = nil, from = nil, to = nil, open = {} }
local WARN_ICON = "|TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:14:14|t "
local NAIVE = "Sales are counted naively: every crafted item sells at the Sell price today, with no undercutting, no deposits lost to expired auctions and nothing left unsold. Selling many of one item pushes its price down."
local ARROW_ICON = "Interface\\ChatFrame\\ChatFrameExpandArrow" -- points right; turned down when open
local pending = false
-- Reagent costs and sale values for the current refresh (see Cost.lua).
local cost

local function redraw() Window:QueueRefresh() end

-- qty = { [itemID] = units } the prices are for (buying from the listings costs more
-- the more are bought); 1 each when nil.
local function newCost(qty)
    return ns.Cost.New({
        buy = function(id) return ns.Prices.Reagent(id, qty and qty[id]) end,
        recipesFor = ns.Data.ByOutput,
        canCraft = ns.Knowledge.Known,
        craft = ns.settings.craftReagents,
        sell = function(r) return ns.Price.Sell(r.o, ns.settings, r.v) end,
        countSales = ns.settings.countSales,
    })
end

local function money(copper)
    if copper == nil then return GREY .. "?|r" end
    return GetMoneyString(math.floor(copper + 0.5), true)
end

-- Money you gain or lose, the same way on both tabs: green with a "+" for a gain, red
-- with a "-" for a loss (the coin icons keep their own colours).
local function gainMoney(copper)
    if copper == nil then return GREY .. "?|r" end
    if copper > 0 then return GREEN .. "+" .. money(copper) .. "|r" end
    if copper < 0 then return RED .. "-" .. money(-copper) .. "|r" end
    return money(0)
end


local function itemName(itemID)
    return ns.ItemName(itemID, redraw) or ("item " .. itemID)
end

local function ago(t)
    local s = math.max(0, time() - t)
    if s < 3600 then return ("%d min ago"):format(math.floor(s / 60)) end
    if s < 86400 then return ("%d h ago"):format(math.floor(s / 3600)) end
    return ("%d d ago"):format(math.floor(s / 86400))
end

-- The professions to offer: the character's own; every one if it has none (or its
-- skills haven't loaded yet), so the window still works.
local function offered()
    local mine = ns.Knowledge.MyProfessions()
    if #mine > 0 then return mine end
    local all = {}
    for _, p in ipairs(ns.PROFESSIONS) do all[#all + 1] = p.id end
    return all
end

-- The profession shown: the one picked while it is offered, else the first offered.
local function currentProf()
    local list = offered()
    for _, id in ipairs(list) do
        if id == state.prof then return state.prof end
    end
    state.prof, state.from, state.to = list[1], nil, nil
    return state.prof
end

-- The default target: the end of the current rank.
local function defaultTo(from, maxRank)
    if maxRank and maxRank > from then return math.min(maxRank, ns.MAX_SKILL) end
    for _, cap in ipairs({ 75, 150, 225, 300 }) do
        if cap > from then return cap end
    end
    return ns.MAX_SKILL
end

-- Where a recipe is learned: "trainer", "Pattern: X (vendor)", "Pattern: X (not seen
-- for sale)". withCost adds the cost (Make money rows; route rows have a cost column).
local function learnText(recipe, cost, how, where, withCost)
    local text
    if how == "item" then
        text = itemName(recipe.i) .. GREY .. (cost and (" (" .. (where == "vendor" and "vendor" or "AH") .. ")")
            or " (not seen for sale)") .. "|r"
    else
        text = "trainer"
    end
    if withCost and cost then text = text .. " " .. money(cost) end
    return text
end

-- Tooltips -------------------------------------------------------------------------------

-- count: whether the crafted items are sold (nil: the Routes: count sales setting).
local function addReagents(recipe, crafts, count)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(crafts and ("Reagents for %d crafts"):format(crafts) or "Reagents per craft")
    local n = crafts or 1
    for i = 1, #recipe.r, 2 do
        local id, amount = recipe.r[i], recipe.r[i + 1] * n
        local unit, via = cost:Unit(id)
        local source = via and "craft" or ns.Prices.ReagentSource(id)
        GameTooltip:AddDoubleLine(("%d × %s"):format(amount, itemName(id)),
            (unit and money(unit * amount) .. " " .. GREY .. "(" .. (source or "?") .. ")|r") or money(nil),
            1, 1, 1, 1, 1, 1)
    end
    local value = cost:Value(recipe, count)
    if value > 0 then
        GameTooltip:AddDoubleLine(("Sold: %d × %s"):format(math.floor(n * (recipe.c or 1) + 0.5), itemName(recipe.o)),
            money(value * n), 0.6, 1, 0.6, 1, 1, 1)
    end
end

local function sourceLabel(key)
    for _, s in ipairs(ns.Price.BUY_SOURCES) do
        if s[1] == key then return s[2]:lower() end
    end
    return key
end

-- Why a reagent is crafted rather than bought: for skill, or because it's cheaper.
local function madeReason(d)
    return ns.Skill.Chance(d.recipe, d.skill, 1) > 0 and "for skill" or "cheaper to craft"
end

local function addMadeReason(d)
    local recipe = d.recipe
    local items = d.crafts * (recipe.c or 1)
    local craft = cost:Craft(recipe)
    local buy = ns.Prices.Reagent(recipe.o, items)
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(("Crafting %d × %s"):format(items, itemName(recipe.o)),
        money(craft and craft * d.crafts), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine(("Buying them (%s)"):format(sourceLabel(ns.settings.buySource)),
        money(buy and buy * items), 1, 1, 1, 1, 1, 1)
    if madeReason(d) == "for skill" then
        GameTooltip:AddLine("Crafted for the skill points it gives (it isn't grey yet), even if buying is cheaper.",
            0.6, 0.6, 0.6, true)
    else
        GameTooltip:AddLine("Grey by now, so crafted only because it's cheaper. Change the Buy price "
            .. "in /pp options, or turn off \"Craft cheaper reagents\".", 0.6, 0.6, 0.6, true)
    end
end

local function showTooltip(row)
    local d = row.data
    local recipe = d.recipe
    if not recipe then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if recipe.o then GameTooltip:SetItemByID(recipe.o) else GameTooltip:SetSpellByID(recipe.id) end
    GameTooltip:AddLine(("%sOrange|r until %d, %syellow|r %d, %sgreen|r %d, %sgrey|r %d"):format(
        COLORS.orange, recipe.y, COLORS.yellow, recipe.y, COLORS.green,
        math.floor((recipe.y + recipe.g) / 2), COLORS.grey, recipe.g), 1, 1, 1)
    if d.kind == "craft" and d.step.info.estimated then
        GameTooltip:AddLine(("Learned at about %d (a guess until a trainer is visited)."):format(d.step.info.learn), 0.6, 0.6, 0.6, true)
    end
    -- A reagent crafted for a step is used up, not sold.
    local count -- nil: the Routes: count sales setting
    if d.kind == "money" then count = true elseif d.kind == "made" then count = false end
    addReagents(recipe, (d.kind == "craft" and d.step.crafts) or (d.kind == "made" and d.crafts) or nil, count)
    if d.kind == "made" then addMadeReason(d) end
    if d.kind == "craft" and d.step.made and #d.step.made > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Crafted along the way (until they turn grey they give skill too)")
        for _, m in ipairs(d.step.made) do
            GameTooltip:AddLine(("%d × %s"):format(m.crafts, m.recipe.n), 1, 1, 1)
        end
    end
    if d.flood then
        local f = d.flood
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(f.listed > 0
            and ("Makes %d to sell, %d listed now (%d%%): selling them all at this price is unlikely."):format(f.items, f.listed, math.floor(f.share * 100 + 0.5))
            or ("Makes %d to sell and none are listed now: there may be few buyers."):format(f.items),
            1, 0.4, 0.4, true)
    end
    if (d.kind == "craft" and d.step.sales > 0) or d.kind == "money" then
        GameTooltip:AddLine("Sales are counted naively; hover the total at the bottom for what that leaves out.", 0.6, 0.6, 0.6, true)
    end
    if d.alts then GameTooltip:AddLine("Known by " .. table.concat(d.alts, ", "), 0.6, 0.8, 1, true) end
    if d.openKey then
        GameTooltip:AddLine(state.open[d.openKey] and "Click to hide the reagents it crafts."
            or "Click to list the reagents it crafts.", 0.6, 0.6, 0.6, true)
    end
    if d.kind == "craft" then
        GameTooltip:AddLine("Right-click to keep this recipe out of routes.", 0.6, 0.6, 0.6, true)
    end
    GameTooltip:Show()
end

local function onRowClick(row, button)
    local d = row.data
    if button == "RightButton" and d.recipe and (d.kind == "craft" or d.kind == "learn") then
        MenuUtil.CreateContextMenu(row, function(_, root)
            root:CreateTitle(d.recipe.n)
            local exclude = root:CreateButton("Exclude this recipe from routes", function()
                ns.Knowledge.SetExcluded(d.recipe, true)
            end)
            -- A locked route doesn't re-plan, so excluding would seem to do nothing.
            if lockedPlan(currentProf()) then
                exclude:SetEnabled(false)
                root:CreateTitle("Untick Lock to change the route")
            end
        end)
        return
    end
    if d.recipe and d.recipe.o and IsModifiedClick("CHATLINK") then
        local _, link = C_Item.GetItemInfo(d.recipe.o)
        if link then HandleModifiedItemClick(link) end
        return
    end
    if d.openKey then
        state.open[d.openKey] = not state.open[d.openKey] or nil
        Window:Refresh()
    end
end

local function onQueue(button)
    local d = button:GetParent().data
    if d and d.recipe and CraftPlannerAPI and CraftPlannerAPI.Enqueue then
        -- Reagents the step crafts for skill are set to craft in CraftPlanner too.
        local craftItems = {}
        for _, m in ipairs(d.step and d.step.made or {}) do craftItems[#craftItems + 1] = m.recipe.o end
        CraftPlannerAPI.Enqueue(d.recipe.id, d.queueCount or 1, craftItems, ns.Data.PlannerInfo(d.recipe))
    end
end

-- Rows ------------------------------------------------------------------------------------

local function buildRow(row)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.Current = row:CreateTexture(nil, "BACKGROUND")
    row.Current:SetAllPoints()
    row.Current:SetColorTexture(1, 0.82, 0, 0.12)
    row.Stripe = row:CreateTexture(nil, "BACKGROUND", nil, -1)
    row.Stripe:SetAllPoints()
    row.Stripe:SetColorTexture(1, 1, 1, 0.03)

    row.Left = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Left:SetSize(RANGE_W, ROW_HEIGHT)
    row.Left:SetPoint("LEFT", 4, 0)
    row.Left:SetJustifyH("LEFT")

    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetSize(ICON_SIZE, ICON_SIZE)
    row.Icon:SetPoint("LEFT", row.Left, "RIGHT", 2, 0)

    row.Arrow = row:CreateTexture(nil, "ARTWORK")
    row.Arrow:SetSize(12, 12)
    row.Arrow:SetPoint("RIGHT", row.Icon, "LEFT", -2, 0)
    row.Arrow:SetTexture(ARROW_ICON)

    row.Queue = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.Queue:SetSize(QUEUE_W, ROW_HEIGHT - 2)
    row.Queue:SetPoint("RIGHT", -2, 0)
    row.Queue:SetText("Queue")
    row.Queue:SetScript("OnClick", onQueue)
    row.Queue:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Add to CraftPlanner's queue")
        local d = self:GetParent().data
        GameTooltip:AddLine(("Queue %d crafts. Its tracker and auction house panel list what to buy."):format(d.queueCount or 1), 1, 1, 1, true)
        if d.step and d.step.made and #d.step.made > 0 then
            GameTooltip:AddLine("The reagents this step crafts are set to craft in CraftPlanner, so the queue makes them too.", 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    row.Queue:SetScript("OnLeave", function() GameTooltip:Hide() end)

    row.Money = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Money:SetSize(MONEY_W, ROW_HEIGHT)
    row.Money:SetPoint("RIGHT", -(QUEUE_W + 6), 0)
    row.Money:SetJustifyH("RIGHT")
    row.Money:SetWordWrap(false)

    row.Extra = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Extra:SetSize(LISTED_W, ROW_HEIGHT)
    row.Extra:SetPoint("RIGHT", row.Money, "LEFT", -4, 0)
    row.Extra:SetJustifyH("RIGHT")
    row.Extra:SetWordWrap(false)

    -- Level tab: a step's total spend and what its crafted items are worth.
    row.Value = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Value:SetSize(MONEY_W, ROW_HEIGHT)
    row.Value:SetPoint("RIGHT", row.Money, "LEFT", -4, 0)
    row.Value:SetJustifyH("RIGHT")
    row.Value:SetWordWrap(false)

    row.Source = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Source:SetSize(SOURCE_W, ROW_HEIGHT)
    row.Source:SetPoint("RIGHT", row.Value, "LEFT", -4, 0)
    row.Source:SetJustifyH("RIGHT")
    row.Source:SetWordWrap(false)

    row.Spend = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Spend:SetSize(MONEY_W, ROW_HEIGHT)
    row.Spend:SetPoint("RIGHT", row.Source, "LEFT", -4, 0)
    row.Spend:SetJustifyH("RIGHT")
    row.Spend:SetWordWrap(false)

    row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)
    row.Name:SetPoint("LEFT", row.Icon, "RIGHT", 6, 0)
    row.Name:SetPoint("RIGHT", row.Extra, "LEFT", -6, 0)

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)

    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", onRowClick)
end

-- Unlearned recipes too when they make an item: the queue gets the recipe from our data
-- (see onQueue).
local function canQueue(recipe)
    return CraftPlannerAPI ~= nil and CraftPlannerAPI.Enqueue ~= nil
        and (recipe.o ~= nil or ns.Knowledge.Known(recipe))
end

local function initRow(row, d)
    if not row.Left then buildRow(row) end
    row.data = d
    row.Current:SetShown(d.current == true)
    row.Stripe:SetShown(d.stripe == true)
    row.Name:SetTextColor(1, 1, 1)
    row.Extra:SetText("")
    row.Spend:SetText("")
    row.Source:SetText("")
    row.Value:SetText("")
    row.Queue:Hide()
    local icon = d.recipe and d.recipe.o and C_Item.GetItemIconByID(d.recipe.o)
    row.Icon:SetTexture(icon or 134400)
    row.Icon:SetShown(d.kind ~= "rank")
    row.Icon:SetDesaturated(d.dim == true)
    row.Arrow:SetShown(d.openKey ~= nil)
    row.Arrow:SetRotation(d.openKey and state.open[d.openKey] and -math.pi / 2 or 0)
    -- Sub-rows (reagents a step crafts) sit indented under their step.
    row.Icon:SetPoint("LEFT", row.Left, "RIGHT", d.kind == "made" and 20 or 2, 0)

    if d.kind == "craft" then
        local s = d.step
        row.Left:SetText(("%d-%d"):format(s.from, s.to))
        -- The colours the step goes through, "orange-green" (the font has no arrow glyph).
        local last = ns.Skill.Color(d.recipe, s.to - 1)
        local colors = COLORS[s.color] .. s.color .. "|r"
        if last ~= s.color then colors = colors .. GREY .. "-|r" .. COLORS[last] .. last .. "|r" end
        row.Name:SetText(("%s%s ×%d  (%s)"):format(d.flood and WARN_ICON or "", d.recipe.n, s.crafts, colors))
        row.Spend:SetText(money(s.spend))
        if not d.recipe.o then
            row.Source:SetText(GREY .. "none|r")
            row.Value:SetText(GREY .. "none|r")
        else
            row.Source:SetText(d.soldAt or GREY .. "?|r")
            row.Value:SetText(money(d.value))
        end
        row.Money:SetText(gainMoney(d.value and d.value - s.spend))
        row.Queue:SetShown(canQueue(d.recipe))
    elseif d.kind == "made" then
        row.Left:SetText("")
        row.Name:SetText(("%s ×%d  %s(%s)|r"):format(d.recipe.n, d.crafts, GREY, madeReason(d)))
        row.Money:SetText("")
    elseif d.kind == "learn" then
        local s = d.step
        row.Left:SetText("")
        row.Name:SetText(YELLOW .. "Learn|r " .. d.recipe.n .. GREY .. " · |r" .. learnText(d.recipe, s.cost, s.how, s.info.where))
        row.Money:SetText(gainMoney(s.cost and -s.cost))
    elseif d.kind == "rank" then
        local s = d.step
        row.Left:SetText(tostring(s.cap))
        row.Name:SetText(YELLOW .. ("Train %s %s|r"):format(s.name, ns.ProfessionName(currentProf()) or "")
            .. (s.cost and "" or GREY .. " · cost known once a trainer is visited|r"))
        row.Money:SetText(gainMoney(s.cost and -s.cost))
    elseif d.kind == "money" then
        local m = d.row
        row.Left:SetText(gainMoney(m.profit))
        row.Left:SetJustifyH("RIGHT")
        local name = d.recipe.n
        if not m.known then
            local how = learnText(d.recipe, m.learnCost, m.how, d.where, true)
            if d.alts then how = "known by " .. d.alts[1] .. (#d.alts > 1 and " +" .. (#d.alts - 1) or "") end
            name = GREY .. name .. "  · " .. how .. "|r"
        end
        row.Name:SetText(name)
        if m.listed == "none" then
            row.Extra:SetText(GREY .. "none|r")
        elseif m.listed then
            row.Extra:SetText(tostring(m.listed))
        else
            row.Extra:SetText(GREY .. "?|r")
        end
        row.Money:SetText(money(m.cost))
        row.Queue:SetShown(canQueue(d.recipe))
    end
    if d.kind ~= "money" then row.Left:SetJustifyH("LEFT") end
    row.Name:SetPoint("RIGHT", d.kind == "money" and row.Extra or row.Spend, "LEFT", -6, 0)
end

-- Building the rows ------------------------------------------------------------------------

local function skillBoxes(prof)
    local rank, maxRank = ns.Knowledge.Skill(prof)
    local from = state.from or rank or 1
    local to = state.to or defaultTo(from, maxRank)
    return from, to, rank, maxRank
end

-- The items the route buys: { [itemID] = units }, with the reagents it crafts broken
-- down into what they are made of. With bags: what is still to buy after this
-- character's bags.
local function routeNeed(route, bags)
    local need, left = {}, {}
    local function have(id) return bags and C_Item.GetItemCount(id) or 0 end
    for _, s in ipairs(route.steps) do
        if s.kind == "craft" then
            local prefer = {}
            for _, m in ipairs(s.made or {}) do prefer[m.recipe] = true end
            for i = 1, #s.recipe.r, 2 do
                cost:Expand(s.recipe.r[i], s.recipe.r[i + 1] * s.crafts, need, have, left, prefer)
            end
        end
    end
    return need
end

-- Copper to buy what the route still needs after this character's bags.
local function toBuy(route)
    local total = 0
    for id, n in pairs(routeNeed(route, true)) do total = total + n * (ns.Prices.Reagent(id, n) or 0) end
    return total
end

local function sameNeed(a, b)
    for id, n in pairs(a) do if b[id] ~= n then return false end end
    for id in pairs(b) do if a[id] == nil then return false end end
    return true
end

-- A route priced at the amounts it buys. Those depend on the route, so it is planned
-- again at the amounts the last one bought until they stop changing (a few passes).
local PASSES = 4
local function plan(opts)
    local qty, route, why = nil, nil, nil
    for _ = 1, PASSES do
        cost = newCost(qty)
        route, why = ns.Plan.Route(opts())
        if not route or ns.settings.buySource ~= "listings" then break end
        local need = routeNeed(route, false)
        if qty and sameNeed(need, qty) then break end
        qty = need
    end
    return route, why
end

-- This character's locked plan for a profession, if any.
function lockedPlan(prof)
    local mine = ns.data.locked[UnitGUID("player")]
    return mine and mine[prof]
end

local function setLocked(prof, on)
    local g = UnitGUID("player")
    if on then
        if not (lastRoute and lastRoute.prof == prof) then return end
        ns.data.locked[g] = ns.data.locked[g] or {}
        ns.data.locked[g][prof] = { from = lastRoute.from, to = lastRoute.to, route = ns.Plan.Freeze(lastRoute.route) }
    elseif ns.data.locked[g] then
        ns.data.locked[g][prof] = nil
    end
end

-- The Sold at column: "Vendor", or the Sell price setting's label for an auction price.
local function soldAtLabel(to)
    if to == "vendor" then return "Vendor" end
    for _, c in ipairs(ns.Price.SELL_SOURCES) do
        if c[1] == ns.settings.sellSource then return c[2] end
    end
    return "AH"
end

local function levelRows()
    local prof = currentProf()
    local from, to, rank, maxRank = skillBoxes(prof)
    local lock = lockedPlan(prof)
    if lock then from, to = lock.from, lock.to end
    if lock or not fromBox:HasFocus() then fromBox:SetNumber(from) end
    if lock or not toBox:HasFocus() then toBox:SetNumber(to) end
    local route, why
    if lock then
        route = ns.Plan.Thaw(lock.route, ns.Data.Get)
        if not route then return {}, "The locked plan uses a recipe this version no longer has. Untick Lock." end
        -- Learn steps follow what this character knows now, not when it was locked.
        route = ns.Plan.Learns(route, ns.Knowledge.Known)
    else
        route, why = plan(function() return {
            recipes = ns.Data.ForProf(prof), from = from, to = to, maxRank = maxRank or 0,
            price = function(id) return (cost:Unit(id)) end,
            value = function(r) return cost:Value(r) end,
            bundle = function(r, s, chance) return cost:Bundle(r, s, chance) end,
            perCraft = ns.settings.perCraft,
            info = function(r) return ns.Knowledge.Info(r, ns.settings.useTrainer, ns.settings.useItems) end,
            rankCost = function(cap) return ns.Knowledge.RankCost(prof, cap) end,
        } end)
        lastRoute = route and { prof = prof, from = from, to = to, route = route } or nil
    end
    local rows = {}
    if not route then
        return rows, why == "noprice"
            and "Reagent prices are missing. Scan at the auction house with AuctionValue."
            or "Nothing to show."
    end
    for _, s in ipairs(route.steps) do
        local d = { kind = s.kind, step = s, recipe = s.recipe, skill = s.from, queueCount = s.crafts }
        if s.kind == "craft" then
            d.current = rank ~= nil and rank >= s.from and rank < s.to
            d.alts = ns.Knowledge.Alts(s.recipe)
            -- What the crafted items sell for, whether or not routes count sales: 0 when
            -- the recipe makes no item (an enchant), nil when the item has no price.
            if s.recipe.o then
                local each, to = cost:Sale(s.recipe, true)
                d.value = each > 0 and s.crafts * each or nil
                d.soldAt = to and soldAtLabel(to)
            else
                d.value = 0
            end
            if s.sales > 0 and cost:SoldTo(s.recipe) == "ah" then
                local items = math.floor(s.crafts * (s.recipe.c or 1) + 0.5)
                local listed = ns.Prices.Listed(s.recipe.o)
                local share = ns.Money.Flood(items, listed, ns.settings.floodWarn)
                if share then d.flood = { items = items, listed = listed == "none" and 0 or listed, share = share } end
            end
            if s.made and #s.made > 0 then d.openKey = s.recipe.id .. ":" .. s.from end
        end
        rows[#rows + 1] = d
        if d.openKey and state.open[d.openKey] then
            for _, m in ipairs(s.made) do
                rows[#rows + 1] = { kind = "made", recipe = m.recipe, crafts = m.crafts, skill = s.from }
            end
        end
    end
    local summary
    if route.sales > 0 then
        summary = ("%s %s (spend %s, sell %s) · to buy %s"):format(
            route.total < 0 and "Profit" or "Cost", route.total < 0 and gainMoney(-route.total) or money(route.total),
            money(route.spend), money(route.sales), money(toBuy(route)))
    else
        summary = ("Total %s · to buy %s"):format(money(route.total), money(toBuy(route)))
    end
    if route.unknownCost then summary = summary .. GREY .. " + ?|r" end
    local flooded = 0
    for _, d in ipairs(rows) do if d.flood then flooded = flooded + 1 end end
    if flooded > 0 then summary = WARN_ICON .. summary end
    if route.sales > 0 then summary = summary .. GREY .. " (?)|r" end
    if lock then summary = "Locked · " .. summary end
    frame.Summary:SetText(summary)
    local message
    if route.stuck and route.stuck == from and not rank then
        message = ("This character hasn't learned %s, so no recipe is usable yet."):format(ns.ProfessionName(prof) or "this profession")
    elseif route.stuck then
        message = ("No usable recipe at skill %d: reagents unpriced, or nothing to learn there."):format(route.stuck)
        if not (ns.settings.useTrainer and ns.settings.useItems) then
            message = message .. " The recipes dropdown can let the route use more."
        end
    elseif #rows == 0 and rank and rank >= ns.MAX_SKILL then
        message = ("Your %s is at %d, as high as it goes. See Make money for what pays."):format(ns.ProfessionName(prof) or "profession", rank)
    elseif #rows == 0 then
        message = ("Set the target skill above %d to plan a route."):format(from)
    end
    return rows, message
end

local function moneyRows()
    local prof = currentProf()
    -- Known recipes, plus (unless Only recipes I know) those this character's skill can
    -- learn now, plus (with Above my skill) the rest.
    local skill = ns.Knowledge.Skill(prof) or 1
    local recipes = {}
    for _, r in ipairs(ns.Data.ForProf(prof)) do
        local keep = ns.Knowledge.Known(r)
        if not keep and not ns.settings.onlyKnown then
            keep = ns.settings.aboveSkill or select(3, ns.Knowledge.Learn(r, true)) <= skill
        end
        if keep then recipes[#recipes + 1] = r end
    end
    local wheres = {}
    local list = ns.Money.Rows({
        recipes = recipes,
        cost = function(id) return (cost:Unit(id)) end,
        value = function(r)
            local v = cost:Value(r, true)
            return v > 0 and v or nil
        end,
        listed = ns.Prices.Listed,
        known = ns.Knowledge.Known,
        learn = function(r)
            local cost, how, _, _, _, where = ns.Knowledge.Learn(r, true)
            wheres[r] = where
            return cost, how
        end,
        minProfit = ns.settings.minProfit,
    })
    local rows = {}
    for _, m in ipairs(list) do
        rows[#rows + 1] = { kind = "money", row = m, recipe = m.recipe, dim = not m.known, queueCount = 1,
            alts = not m.known and ns.Knowledge.Alts(m.recipe) or nil, where = wheres[m.recipe] }
    end
    frame.Summary:SetText(("%d recipes · profit per craft%s %s(?)|r"):format(#rows,
        (ns.settings.ahCut and ns.settings.sellSource ~= "vendor") and " after the 5% AH cut" or "", GREY))
    return rows, #rows == 0 and "No recipe makes that much. Lower the minimum, or scan at the auction house." or nil
end

function Window:Refresh()
    if not (frame and frame:IsShown()) then return end
    local level = state.tab == "level"
    for i, t in ipairs(TABS) do
        if t.key == state.tab then PanelTemplates_SetTab(frame, i) end
    end
    frame:SetPortraitToAsset(profIcon(currentProf()))
    for _, h in ipairs(headings.level) do h:SetShown(level) end
    for _, h in ipairs(headings.money) do h:SetShown(not level) end
    for _, w in ipairs(frame.levelWidgets) do w:SetShown(level) end
    for _, w in ipairs(frame.moneyWidgets) do w:SetShown(not level) end
    sourcesDropdown:GenerateMenu()
    excludedButton:SetText(("Excluded (%d)"):format(#ns.ExcludedFor(currentProf())))
    local locked = lockedPlan(currentProf()) ~= nil
    lockCheck:SetChecked(locked)
    for _, w in ipairs({ fromBox, toBox, reset, sourcesDropdown, excludedButton }) do usable(w, not locked) end
    knownCheck:SetChecked(ns.settings.onlyKnown)
    aboveCheck:SetChecked(ns.settings.aboveSkill)
    usable(aboveCheck, not ns.settings.onlyKnown)
    profDropdown:GenerateMenu()

    frame.Summary:SetText("")
    cost = newCost()
    local rows, message
    if level then rows, message = levelRows() else rows, message = moneyRows() end
    -- Lock needs a route to keep: one is planned (or already locked) for this profession.
    usable(lockCheck, locked or (lastRoute ~= nil and lastRoute.prof == currentProf()))
    for i, d in ipairs(rows) do d.stripe = i % 2 == 0 end
    scrollBox:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
    frame.Empty:SetText(message or "")
    frame.Empty:SetShown(#rows == 0 and message ~= nil)
    local last = ns.Prices.LastScan()
    local footer
    if not AuctionValueAPI then
        footer = RED .. "AuctionValue is not loaded: no prices.|r"
    else
        footer = "Scanned " .. (last and ago(last) or "never")
    end
    if #rows > 0 and message then footer = footer .. "  ·  " .. YELLOW .. message .. "|r" end
    frame.Footer:SetText(footer)
end

-- New data and loaded item names arrive in bursts; redraw once per frame.
function Window:QueueRefresh()
    if pending or not (frame and frame:IsShown()) then return end
    pending = true
    C_Timer.After(0, function()
        pending = false
        Window:Refresh()
    end)
end

-- Building the frame ---------------------------------------------------------------------

local function savePosition()
    local point, _, _, x, y = frame:GetPoint()
    ns.settings.windowPoint, ns.settings.windowX, ns.settings.windowY = point, x, y
end

local function label(parent, text, anchor, x)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    fs:SetPoint("LEFT", anchor, "RIGHT", x or 8, 0)
    fs:SetText(text)
    return fs
end

local function skillBox(onChange)
    local box = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    box:SetSize(36, 20)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(3)
    local function commit(self)
        local n = self:GetNumber()
        if n and n >= 1 then onChange(math.min(n, ns.MAX_SKILL)) end
        self:ClearFocus()
        Window:Refresh()
    end
    box:SetScript("OnEnterPressed", commit)
    box:SetScript("OnEditFocusLost", function(self)
        local n = self:GetNumber()
        if n and n >= 1 then onChange(math.min(n, ns.MAX_SKILL)) end
        Window:QueueRefresh()
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

-- Enables or disables a control and greys its text: edit boxes and our checkbox labels
-- don't grey themselves.
function usable(w, on)
    w:SetEnabled(on)
    -- A dropdown's .text is its label string, not a font string; it greys itself.
    local fs = type(w.text) == "table" and w.text or (w.SetTextColor and w)
    if not (fs and fs.SetTextColor) then return end
    fs.enabledColor = fs.enabledColor or { fs:GetTextColor() }
    if on then fs:SetTextColor(unpack(fs.enabledColor)) else fs:SetTextColor(0.5, 0.5, 0.5) end
end

-- The profession's icon: from its spellbook entry when learned, else ours.
function profIcon(id)
    if GetProfessions then
        for _, index in pairs({ GetProfessions() }) do
            local _, icon, _, _, _, _, line = GetProfessionInfo(index)
            if line == id and icon then return icon end
        end
    end
    return ICONS[id] or 134400
end

-- A hover tooltip: a title and a line (or a function giving one). Shown on disabled
-- controls too, where it says why they can't be used.
local function tip(w, title, body)
    if w.SetMotionScriptsWhileDisabled then w:SetMotionScriptsWhileDisabled(true) end
    w:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title)
        local text = type(body) == "function" and body() or body
        if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
        if self.IsEnabled and not self:IsEnabled() and lockedPlan(currentProf()) then
            GameTooltip:AddLine("Untick Lock to change the route.", 1, 0.4, 0.4, true)
        end
        GameTooltip:Show()
    end)
    w:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- A heading over a column of the list.
local function heading(text, point, x, width, justify)
    local h = frame.Inset:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    h:SetPoint(point, frame.Inset, point, x, -4)
    h:SetSize(width, HEADER - 6)
    h:SetJustifyH(justify or "LEFT")
    h:SetText(text)
    return h
end

local function checkbox(text, tooltip, set)
    local cb = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb.text = cb.Text or cb:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    cb.text:SetText(text)
    cb.text:ClearAllPoints()
    cb.text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    cb:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
        Window:Refresh()
    end)
    cb:SetMotionScriptsWhileDisabled(true)
    cb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(text)
        GameTooltip:AddLine(tooltip, 1, 1, 1, true)
        if not self:IsEnabled() then
            GameTooltip:AddLine(self == aboveCheck and "Untick Only recipes I know to use this."
                or "Nothing to lock yet: a route needs prices first.", 1, 0.4, 0.4, true)
        end
        GameTooltip:Show()
    end)
    cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return cb
end

local function create()
    frame = CreateFrame("Frame", "ProfessionPlanFrame", UIParent, "ButtonFrameTemplate")
    ButtonFrameTemplate_HideButtonBar(frame)
    frame:SetTitle("ProfessionPlan")
    frame:SetSize(WIDTH, HEIGHT)
    local s = ns.settings
    frame:SetPoint(s.windowPoint, UIParent, s.windowPoint, s.windowX, s.windowY)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        savePosition()
    end)
    frame:SetScript("OnShow", function() Window:Refresh() end)
    frame:Hide()
    table.insert(UISpecialFrames, "ProfessionPlanFrame") -- Esc closes it

    -- Tabs under the window, like Blizzard's.
    for i, t in ipairs(TABS) do
        local tab = CreateFrame("Button", "ProfessionPlanFrameTab" .. i, frame, "PanelTabButtonTemplate")
        tab:SetID(i)
        tab:SetText(t.label)
        tab:SetScript("OnClick", function()
            state.tab = t.key
            Window:Refresh()
        end)
        tip(tab, t.label, t.key == "level" and "The cheapest way from one skill to another, step by step."
            or "What each recipe earns per craft at today's auction prices.")
        if i == 1 then tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 12, 2) end
    end
    PanelTemplates_SetNumTabs(frame, #TABS)

    -- First line: the profession, the skill range and Lock.
    profDropdown = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
    profDropdown:SetWidth(200)
    profDropdown:SetPoint("TOPLEFT", frame, "TOPLEFT", LEFT, -30)
    profDropdown:SetupMenu(function(_, root)
        for _, id in ipairs(offered()) do
            local name = ns.ProfessionName(id)
            local rank = ns.Knowledge.Skill(id)
            local text = rank and ("%s (%d)"):format(name, rank) or name
            root:CreateRadio(text, function() return currentProf() == id end, function()
                state.prof, state.from, state.to = id, nil, nil
                Window:Refresh()
            end)
        end
    end)
    profDropdown:SetTooltip(function(tooltip)
        tooltip:SetText("Profession")
        tooltip:AddLine("The profession to plan. Lists the ones this character has learned.", 1, 1, 1, true)
    end)

    local fromLabel = label(frame, "Skill", profDropdown, 16)
    fromBox = skillBox(function(n) state.from = n end)
    fromBox:SetPoint("LEFT", fromLabel, "RIGHT", 10, 0)
    tip(fromBox, "Start at skill", "The skill the route starts from: your current skill unless you type another (1-300). Enter applies it.")
    local arrow = label(frame, "to", fromBox, 6)
    toBox = skillBox(function(n) state.to = n end)
    toBox:SetPoint("LEFT", arrow, "RIGHT", 10, 0)
    tip(toBox, "Target skill", "The skill the route ends at (up to 300). Enter applies it.")
    reset = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    reset:SetSize(60, 20)
    reset:SetPoint("LEFT", toBox, "RIGHT", 6, 0)
    reset:SetText("Reset")
    reset:SetScript("OnClick", function()
        state.from, state.to = nil, nil
        Window:Refresh()
    end)
    tip(reset, "Reset", "Back to your current skill and its current cap.")
    lockCheck = checkbox("Lock",
        "Keep this route as it is now: changes to prices, recipes or your skill no longer re-plan it. Untick to plan again.",
        function(v) setLocked(currentProf(), v) end)
    lockCheck:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -48, -28)

    -- Second line: what routes may use (Level), or the list's filters (Make money).
    local recipesLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    recipesLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", LEFT + 4, -66)
    recipesLabel:SetText("Recipes")
    sourcesDropdown = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
    sourcesDropdown:SetWidth(230)
    sourcesDropdown:SetPoint("LEFT", recipesLabel, "RIGHT", 8, 0)
    -- Known recipes are always used; the two ticks add trainer and recipe-item ones.
    sourcesDropdown:SetSelectionText(function() return ns.RecipesLabel() end)
    sourcesDropdown:SetupMenu(function(_, root)
        root:CreateTitle("Known recipes, plus:")
        for _, c in ipairs({ { "useTrainer", "Trainer recipes" }, { "useItems", "Recipe items" } }) do
            root:CreateCheckbox(c[2], function() return ns.settings[c[1]] end, function()
                ns.settings[c[1]] = not ns.settings[c[1]]
                Window:Refresh()
            end)
        end
    end)
    sourcesDropdown:SetTooltip(function(tooltip)
        tooltip:SetText("Recipes routes use")
        tooltip:AddLine(ns.RECIPES_TIP, 1, 1, 1, true)
        if lockedPlan(currentProf()) then tooltip:AddLine("Untick Lock to change the route.", 1, 0.4, 0.4, true) end
    end)
    -- The recipes taken out of routes (right-click a step): untick to let one back in.
    excludedButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    excludedButton:SetSize(110, 22)
    excludedButton:SetPoint("LEFT", sourcesDropdown, "RIGHT", 8, 0)
    excludedButton:SetScript("OnClick", function(self) ns.PickExcluded(self, currentProf()) end)
    tip(excludedButton, "Excluded recipes", "Recipes kept out of routes. Right-click a step to add one; click here to let them back in.")
    frame.levelWidgets = { fromLabel, fromBox, arrow, toBox, reset, lockCheck, recipesLabel, sourcesDropdown, excludedButton }

    local minLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    minLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", LEFT + 4, -66)
    minLabel:SetText("Minimum profit")
    minDropdown = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
    minDropdown:SetWidth(90)
    minDropdown:SetPoint("LEFT", minLabel, "RIGHT", 8, 0)
    minDropdown:SetupMenu(function(_, root)
        for _, c in ipairs(ns.MIN_PROFITS) do
            root:CreateRadio(c[2], function() return ns.settings.minProfit == c[1] end, function()
                ns.settings.minProfit = c[1]
                Window:Refresh()
            end)
        end
    end)
    minDropdown:SetTooltip(function(tooltip)
        tooltip:SetText("Minimum profit")
        tooltip:AddLine("Hide recipes that earn less than this per craft.", 1, 1, 1, true)
    end)
    knownCheck = checkbox("Only recipes I know", "List only recipes this character knows.",
        function(v) ns.settings.onlyKnown = v end)
    knownCheck:SetPoint("LEFT", minDropdown, "RIGHT", 12, 0)
    aboveCheck = checkbox("Above my skill",
        "Also list recipes you don't know and can't learn yet at your current skill.",
        function(v) ns.settings.aboveSkill = v end)
    aboveCheck:SetPoint("LEFT", knownCheck.text, "RIGHT", 12, 0)
    frame.moneyWidgets = { minLabel, minDropdown, knownCheck, aboveCheck }

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -TOP + 8)
    frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 28)

    -- Column headings, lined up with the rows (see buildRow).
    local name = 4 + RANGE_W + 2 + ICON_SIZE + 6 + 4
    local moneyRight = -(22 + QUEUE_W + 6)
    headings = {
        level = {
            heading("Skill", "TOPLEFT", 8, RANGE_W),
            heading("Step", "TOPLEFT", name, 200),
            heading("Total cost", "TOPRIGHT", moneyRight - 2 * (MONEY_W + 4) - SOURCE_W - 4, MONEY_W, "RIGHT"),
            heading("Sold at", "TOPRIGHT", moneyRight - 2 * (MONEY_W + 4), SOURCE_W, "RIGHT"),
            heading("Crafted value", "TOPRIGHT", moneyRight - MONEY_W - 4, MONEY_W, "RIGHT"),
            heading("Profit", "TOPRIGHT", moneyRight, MONEY_W, "RIGHT"),
        },
        money = {
            heading("Profit", "TOPLEFT", 8, RANGE_W, "RIGHT"),
            heading("Recipe", "TOPLEFT", name, 200),
            heading("Listed", "TOPRIGHT", moneyRight - MONEY_W - 4, LISTED_W, "RIGHT"),
            heading("Cost per craft", "TOPRIGHT", moneyRight, MONEY_W, "RIGHT"),
        },
    }
    local rule = frame.Inset:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(1, 0.82, 0, 0.25)
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", 6, -HEADER)
    rule:SetPoint("TOPRIGHT", -6, -HEADER)

    scrollBox = CreateFrame("Frame", nil, frame.Inset, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", 4, -HEADER - 2)
    scrollBox:SetPoint("BOTTOMRIGHT", -22, 4)
    local scrollBar = CreateFrame("EventFrame", nil, frame.Inset, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 6, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 6, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(ROW_HEIGHT)
    view:SetElementInitializer("Button", initRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

    frame.Empty = frame.Inset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.Empty:SetPoint("CENTER")
    frame.Empty:SetWidth(WIDTH - 60)

    -- The tab's summary on the right of the footer, the scan age and messages on the left.
    frame.Summary = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.Summary:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 9)
    frame.Summary:SetJustifyH("RIGHT")
    frame.Summary:SetWordWrap(false)
    -- Hovering the summary explains what the profit and sales figures leave out.
    local hover = CreateFrame("Frame", nil, frame)
    hover:SetAllPoints(frame.Summary)
    hover:EnableMouse(true)
    hover:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(state.tab == "level" and "Route total" or "Profit per craft")
        GameTooltip:AddLine(NAIVE, 1, 1, 1, true)
        if state.tab == "level" then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(WARN_ICON .. "marks a step that makes many more than are listed (Routes: flood warning, in /pp options).", 0.8, 0.8, 0.8, true)
        end
        GameTooltip:Show()
    end)
    hover:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.Footer = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.Footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 9)
    frame.Footer:SetPoint("RIGHT", frame.Summary, "LEFT", -12, 0)
    frame.Footer:SetJustifyH("LEFT")
    frame.Footer:SetWordWrap(false)
end

function Window:Toggle()
    if not frame then create() end
    frame:SetShown(not frame:IsShown())
end

-- Toggles the window on a profession (a skill line): shows it there, or hides it when
-- it is already showing that one. A profession the plan doesn't cover just toggles.
function Window:ToggleFor(skillLine)
    local known = false
    for _, p in ipairs(ns.PROFESSIONS) do
        if p.id == skillLine then known = true end
    end
    if not frame then create() end
    if not known or (frame:IsShown() and currentProf() == skillLine) then
        return self:Toggle()
    end
    if currentProf() ~= skillLine then state.prof, state.from, state.to = skillLine, nil, nil end
    if frame:IsShown() then self:Refresh() else frame:Show() end
end

ns.OnLoaded(function()
    if AuctionValueAPI then AuctionValueAPI.OnChange(redraw) end
    ns.Knowledge.OnChange(redraw)
    ns.On("SKILL_LINES_CHANGED", redraw)
    ns.On("BAG_UPDATE_DELAYED", redraw)
    if CraftPlannerAPI and CraftPlannerAPI.OnChange then CraftPlannerAPI.OnChange(redraw) end
end)
