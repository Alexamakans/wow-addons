-- Which stacks make up an exact count of one item, and what has to be split off. Pure.
local _, ns = ...

local Split = {}
ns.Split = Split

-- stacks: stacks of one item. Whole stacks are taken largest first while they fit in
-- want. A remainder comes from the smallest stack left over that is larger than it:
-- split = { stack, count }. Without one (too few in the bags) split is nil and the
-- caller reports the shortfall.
function Split.Pick(stacks, want)
    local sorted = {}
    for i, s in ipairs(stacks) do sorted[i] = s end
    table.sort(sorted, function(a, b) return (a.count or 1) > (b.count or 1) end)
    local picked, taken, sum = {}, {}, 0
    for _, s in ipairs(sorted) do
        local n = s.count or 1
        if sum + n <= want then
            picked[#picked + 1] = s
            taken[s] = true
            sum = sum + n
        end
    end
    local rest = want - sum
    if rest <= 0 then return picked, nil end
    for i = #sorted, 1, -1 do
        local s = sorted[i]
        if not taken[s] and (s.count or 1) > rest then return picked, { stack = s, count = rest } end
    end
    return picked, nil
end
