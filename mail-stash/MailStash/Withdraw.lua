-- What to take out of the bank for the craft queue's requests. Pure.
local _, ns = ...

local Withdraw = {}
ns.Withdraw = Withdraw

Withdraw.NO_SPACE = "Not enough free bag space"

-- The part of the requests that can come from this character's bank and bags: the
-- mail and crafted parts can't. { [itemID] = count }
function Withdraw.Wanted(sends)
    local wanted = {}
    for _, s in ipairs(sends or {}) do
        wanted[s.itemID] = (wanted[s.itemID] or 0) + (s.bags or 0) + (s.bank or 0)
    end
    return wanted
end

-- bankStacks: { {bag, slot, id, count} }; bagCounts: { [itemID] = n } already in the
-- bags; sends: CraftPlannerAPI.Sends(me); freeSlots: free bag slots.
-- Returns moves = { {bag, slot, id, count, split} }, whole stacks first, and a reason when
-- the free slots ran out. Every move is counted as needing one free slot.
function Withdraw.Plan(bankStacks, bagCounts, sends, freeSlots, needed)
    needed = needed or {}
    local ids, byItem = {}, {}
    for id in pairs(Withdraw.Wanted(sends)) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, s in ipairs(bankStacks) do
        byItem[s.id] = byItem[s.id] or {}
        table.insert(byItem[s.id], s)
    end
    local wanted = Withdraw.Wanted(sends)
    local whole, splits = {}, {}
    for _, id in ipairs(ids) do
        local want = wanted[id] - math.max(0, (bagCounts[id] or 0) - (needed[id] or 0))
        if want > 0 and byItem[id] then
            local picked, split = ns.Split.Pick(byItem[id], want)
            for _, s in ipairs(picked) do
                whole[#whole + 1] = { bag = s.bag, slot = s.slot, id = id, count = s.count, split = false }
            end
            if split then
                splits[#splits + 1] = { bag = split.stack.bag, slot = split.stack.slot, id = id, count = split.count, split = true }
            end
        end
    end
    local moves = whole
    for _, m in ipairs(splits) do moves[#moves + 1] = m end
    if #moves > freeSlots then
        for i = #moves, freeSlots + 1, -1 do moves[i] = nil end
        return moves, Withdraw.NO_SPACE
    end
    return moves
end
