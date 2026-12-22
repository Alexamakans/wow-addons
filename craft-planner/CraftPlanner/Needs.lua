-- Needs: what every character's craft queue still needs, across all queues, alts and the AH.
-- Pure Lua: touches no WoW globals.
local _, ns = ...

local Plan = ns.Plan
local Needs = {}
ns.Needs = Needs

local EPS = 1e-9

local function newChar()
    return { entries = {}, crafts = {}, collect = {}, requests = {}, sends = {}, buys = {}, items = {}, fromBags = {} }
end

-- One walk over every queue, oldest first, sharing one stock pool.
-- ownOnly (pass 1): each owner uses only its own stock, and `reserved[owner][itemID]` records
-- what it took. Otherwise (pass 2) a character offers to other owners only its stock beyond
-- what its own queue reserved; its own queue still takes from all of its own stock first.
-- actual (pass 2, optional): records what each owner really took from its own stock.
local function walk(input, ownOnly, reserved, actual)
    local byChar, merged = {}, {}
    local pool, held = {}, {}

    local function char(guid)
        local c = byChar[guid]
        if not c then c = newChar(); byChar[guid] = c end
        return c
    end

    -- Adds `n` to `field` (default "count") of the row of `list` keyed by `key`, creating it
    -- from `fields` the first time.
    local function merge(list, key, fields, n, field)
        field = field or "count"
        local row = merged[key]
        if not row then
            row = fields; row[field] = 0
            merged[key] = row
            list[#list + 1] = row
        end
        row[field] = row[field] + n
        return row
    end

    -- pool[itemID][guid] = { bags, mail, bank, have }, usable characters only; have is the
    -- untouched bag count.
    local function stockOf(itemID)
        local p = pool[itemID]
        if p then return p end
        p = {}
        pool[itemID] = p
        for _, h in ipairs(input.holdings(itemID) or {}) do
            if h.guid and input.usable(h.guid) ~= false then
                local bags = h.bags or 0
                p[h.guid] = { bags = bags, mail = h.mail or 0, bank = h.bank or 0, have = bags }
            end
        end
        return p
    end

    -- How much of `guid`'s `itemID` its own queue still holds back from other queues.
    local function heldBack(guid, itemID)
        if not held[guid] then
            held[guid] = {}
            for id, n in pairs(reserved[guid] or {}) do held[guid][id] = n end
        end
        return held[guid][itemID] or 0, held[guid]
    end

    local function request(owner, from, itemID, bags, bank, mail, crafted)
        local function add(list, key, fields)
            local row = merge(list, key, fields, bags + bank + mail + crafted)
            row.bags, row.bank, row.mail = row.bags + bags, row.bank + bank, row.mail + mail
            if crafted > 0 then row.crafted = true end
        end
        local key = owner .. "|" .. from .. "|" .. itemID
        add(char(owner).requests, "req|" .. key,
            { itemID = itemID, from = from, bags = 0, bank = 0, mail = 0, crafted = false })
        add(char(from).sends, "send|" .. key,
            { itemID = itemID, to = owner, bags = 0, bank = 0, mail = 0, crafted = false })
    end

    -- Uses up to `need` of `itemID` for `owner`'s queue; returns what's still short.
    local function take(owner, itemID, need)
        local p, c = stockOf(itemID), char(owner)
        local mine = p[owner]
        local item = c.items[itemID]
        if not item then
            item = { need = 0, have = mine and mine.have or 0 }
            c.items[itemID] = item
        end
        item.need = item.need + need

        if mine then
            local function use(loc)
                local n = math.min(mine[loc], need)
                mine[loc], need = mine[loc] - n, need - n
                return n
            end
            local bags, mail, bank = use("bags"), use("mail"), use("bank")
            if bags > 0 then c.fromBags[itemID] = (c.fromBags[itemID] or 0) + bags end
            if mail > 0 then
                merge(c.collect, owner .. "|collect|" .. itemID .. "|mail", { itemID = itemID, where = "mail" }, mail)
            end
            if bank > 0 then
                merge(c.collect, owner .. "|collect|" .. itemID .. "|bank", { itemID = itemID, where = "bank" }, bank)
            end
            local took = bags + mail + bank
            if ownOnly then
                reserved[owner] = reserved[owner] or {}
                reserved[owner][itemID] = (reserved[owner][itemID] or 0) + took
            else
                local left, t = heldBack(owner, itemID)
                t[itemID] = math.max(0, left - took)
                if actual and took > 0 then
                    actual[owner] = actual[owner] or {}
                    actual[owner][itemID] = (actual[owner][itemID] or 0) + took
                end
            end
        end
        if ownOnly or need <= EPS then return need end

        -- Other characters' offers: what's left once their own queue's share (taken bags →
        -- mail → bank, as that queue takes it) is held back.
        local offers = {}
        for guid, s in pairs(p) do
            if guid ~= owner then
                local r = heldBack(guid, itemID)
                local rb = math.min(s.bags, r); r = r - rb
                local rm = math.min(s.mail, r); r = r - rm
                local rk = math.min(s.bank, r)
                local o = { guid = guid, s = s, bags = s.bags - rb, bank = s.bank - rk, mail = s.mail - rm }
                o.total = o.bags + o.bank + o.mail
                if o.total > 0 then offers[#offers + 1] = o end
            end
        end
        table.sort(offers, function(a, b)
            if a.total ~= b.total then return a.total > b.total end
            return a.guid < b.guid
        end)
        for _, o in ipairs(offers) do
            if need <= EPS then break end
            local function use(loc)
                local n = math.min(o[loc], need)
                o.s[loc], need = o.s[loc] - n, need - n
                return n
            end
            local bags, bank, mail = use("bags"), use("bank"), use("mail")
            request(owner, o.guid, itemID, bags, bank, mail, 0)
        end
        return need
    end

    local function craft(crafter, node, crafts, owner)
        merge(char(crafter).crafts, crafter .. "|craft|" .. node.itemID .. "|" .. owner,
            { itemID = node.itemID, recipeID = node.recipe.recipeID, forGuid = owner }, crafts, "crafts")
    end

    -- Like Plan's shortfall: stock first, a crafted remainder in whole crafts.
    local function visit(owner, node, scale)
        local need = Plan.Ceil(node.amount * scale) -- whole items
        local short = node.itemID and take(owner, node.itemID, need) or need
        if short <= EPS or not node.itemID then return end
        if node.mode == "craft" then
            local crafts = Plan.Ceil(short / Plan.MinYield(node.recipe.qmin))
            local crafter = node.crafterGuid or owner
            local childScale = crafts * Plan.AvgYield(node.recipe) / node.amount
            if crafter == owner then
                craft(owner, node, crafts, owner)
                for _, child in ipairs(node.children) do visit(owner, child, childScale) end
                return
            elseif input.usable(crafter) ~= false then
                -- The alt crafts it: its reagents are the alt's to gather (its own stock,
                -- then requests to others, then buys).
                request(owner, crafter, node.itemID, 0, 0, 0, short)
                craft(crafter, node, crafts, owner)
                for _, child in ipairs(node.children) do visit(crafter, child, childScale) end
                return
            end
        end
        merge(char(owner).buys, owner .. "|buy|" .. node.itemID, { itemID = node.itemID }, short)
    end

    for _, q in ipairs(input.queues) do
        local c = char(q.owner)
        for _, entry in ipairs(q.entries) do
            local recipe = input.recipe(entry.recipeID)
            c.entries[#c.entries + 1] = { recipeID = entry.recipeID, remaining = entry.remaining, output = recipe and recipe.output }
            if recipe then
                local ctx = setmetatable({ output = recipe.output }, { __index = input.ctxFor(q.owner) })
                local plan = Plan.Build(ctx, recipe.slots)
                for _, row in ipairs(plan.rows) do visit(q.owner, row, entry.remaining) end
            end
        end
        -- Its real takes are already out of the pool; whatever pass 1 reserved beyond them
        -- (say, reagents for an intermediate alts ended up supplying) is free for later queues.
        held[q.owner] = {}
    end
    return byChar
end

-- input: queues (queue:All()), recipe(recipeID), ctxFor(ownerGuid) (a Plan ctx whose recipeFor
-- returns the crafter GUID), holdings(itemID) (GlobalInventoryAPI.Holdings shape), usable(guid),
-- unit(itemID, n) -> copper|nil (per unit, buying n), costFor(itemID, n) -> copper|nil, available (may be nil),
-- nameOf(guid). Returns { byChar = { [guid] = { entries, crafts, collect, requests, sends,
-- buys, items, fromBags, fromStock, ownStock } } }; see the craft queue plan, Task 4, for each row's fields.
-- The craft queue as an ns.Requests source: what each character's own queue takes from its
-- own stock (keep), and what it is to mail to other characters' queues (sends; claim is the
-- part it holds now, the rest it crafts first). nameOf(guid) -> "First Last".
function Needs.Requests(result, nameOf)
    local keep, sends = {}, {}
    for guid, c in pairs(result and result.byChar or {}) do
        for id, n in pairs(c.ownStock or {}) do
            if n > 0 then
                keep[guid] = keep[guid] or {}
                keep[guid][id] = { count = n, reason = "queued for crafting" }
            end
        end
        for _, s in ipairs(c.sends or {}) do
            sends[#sends + 1] = { from = guid, to = s.to, toName = nameOf(s.to), itemID = s.itemID,
                count = s.count, claim = s.bags + s.bank + s.mail, reason = "for crafting",
                bags = s.bags, bank = s.bank, mail = s.mail }
        end
    end
    return { keep = keep, sends = sends }
end

function Needs.Compute(input)
    -- Pass 1 guesses each owner's share from its own stock alone; a first pass 2 shows what
    -- it really takes once alts supply some of it (say, an intermediate), and the final walk
    -- holds back only that, so older queues are offered the rest instead of buying it.
    local reserved, actual = {}, {}
    walk(input, true, reserved)
    walk(input, false, reserved, actual)
    local took = {}
    local byChar = walk(input, false, actual, took)
    -- What each character's own queue takes from its own stock (bags, mail and bank),
    -- plus what it is to send to other characters' queues.
    for guid, c in pairs(byChar) do
        c.fromStock = took[guid] or {}
        c.ownStock = {}
        for id, n in pairs(c.fromStock) do c.ownStock[id] = n end
        for _, s in ipairs(c.sends) do
            c.fromStock[s.itemID] = (c.fromStock[s.itemID] or 0) + s.bags + s.bank + s.mail
        end
    end
    for _, c in pairs(byChar) do
        for _, row in ipairs(c.buys) do
            local cost, available
            if input.costFor then cost, available = input.costFor(row.itemID, row.count) end
            if type(cost) == "number" then
                row.available = available
                -- The ladder may list fewer than needed: the rest at the unit price.
                if type(available) == "number" and available < row.count then
                    local u = input.unit(row.itemID, row.count)
                    row.cost = u and cost + (row.count - available) * u
                else
                    row.cost = cost
                end
            else
                local unit = input.unit(row.itemID, row.count)
                row.cost = unit and unit * row.count
            end
        end
        table.sort(c.buys, function(a, b)
            if (a.cost == nil) ~= (b.cost == nil) then return a.cost ~= nil end
            if a.cost ~= b.cost then return a.cost > b.cost end
            return a.itemID < b.itemID
        end)
    end
    return { byChar = byChar }
end

-- What other characters' queues still have to buy, for a character that can buy it for them
-- and mail it: { itemID, count, forGuid, cost, available } rows, by character, then item. soulbound(itemID) is
-- true for items that can't be mailed, false for items that can, and nil while unknown; only
-- false is listed.
function Needs.OthersBuys(result, me, soulbound)
    local rows = {}
    for guid, c in pairs(result.byChar) do
        if guid ~= me then
            for _, b in ipairs(c.buys) do
                if b.count > 0 and soulbound(b.itemID) == false then
                    rows[#rows + 1] = { itemID = b.itemID, count = b.count, forGuid = guid,
                        cost = b.cost, available = b.available }
                end
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.forGuid ~= b.forGuid then return a.forGuid < b.forGuid end
        return a.itemID < b.itemID
    end)
    return rows
end

-- The auction house shopping list for `me`: my buys and other characters' mailable ones
-- (OthersBuys), one row per item: { itemID, count, cost, available, others = { {guid, count} } }.
-- cost is the sum of the rows' costs, nil if any is unpriced. Highest cost first, unpriced last.
function Needs.ShoppingList(result, me, soulbound)
    local list, byItem = {}, {}
    local function add(b, guid)
        local row = byItem[b.itemID]
        if not row then
            row = { itemID = b.itemID, count = 0, cost = 0, others = {} }
            byItem[b.itemID] = row
            list[#list + 1] = row
        end
        row.count = row.count + b.count
        row.cost = row.cost and b.cost and row.cost + b.cost or nil
        if b.available and (not row.available or b.available > row.available) then row.available = b.available end
        if guid then row.others[#row.others + 1] = { guid = guid, count = b.count } end
    end
    local mine = result.byChar[me]
    for _, b in ipairs(mine and mine.buys or {}) do
        if b.count > 0 then add(b) end
    end
    for _, b in ipairs(Needs.OthersBuys(result, me, soulbound)) do add(b, b.forGuid) end
    table.sort(list, function(a, b)
        if (a.cost == nil) ~= (b.cost == nil) then return a.cost ~= nil end
        if a.cost ~= b.cost then return a.cost > b.cost end
        return a.itemID < b.itemID
    end)
    return list
end
