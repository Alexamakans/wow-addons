-- Circles: a node seen from somewhere lies within r yards of that spot. A node's
-- pin goes where all its circles overlap, as deep inside them as possible.
local _, ns = ...

local Geo = {}
ns.Geo = Geo

local sqrt, huge = math.sqrt, math.huge

function Geo.Dist(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return sqrt(dx * dx + dy * dy)
end

-- How far (x, y) is inside every circle: min(r - distance). Negative when outside one.
local function slack(circles, x, y)
    local s = huge
    for i = 1, #circles do
        local c = circles[i]
        local v = c[3] - Geo.Dist(x, y, c[1], c[2])
        if v < s then s = v end
    end
    return s
end

local function search(circles, x0, x1, y0, y1, step, bx, by, bs)
    local x = x0
    while x <= x1 + 1e-9 do
        local y = y0
        while y <= y1 + 1e-9 do
            local s = slack(circles, x, y)
            if s > bs then bx, by, bs = x, y, s end
            y = y + step
        end
        x = x + step
    end
    return bx, by, bs
end

-- The point deepest inside all circles ({x, y, r} each), and how deep (slack >= 0:
-- they overlap). When they don't overlap, the point where the overlap fails least.
function Geo.Best(circles)
    local x0, x1, y0, y1 = -huge, huge, -huge, huge
    for _, c in ipairs(circles) do
        x0, x1 = math.max(x0, c[1] - c[3]), math.min(x1, c[1] + c[3])
        y0, y1 = math.max(y0, c[2] - c[3]), math.min(y1, c[2] + c[3])
    end
    if x0 > x1 or y0 > y1 then -- no common box: search between the centres
        x0, x1, y0, y1 = huge, -huge, huge, -huge
        for _, c in ipairs(circles) do
            x0, x1 = math.min(x0, c[1]), math.max(x1, c[1])
            y0, y1 = math.min(y0, c[2]), math.max(y1, c[2])
        end
    end
    local bx, by, bs = search(circles, x0, x1, y0, y1, 4, x0, y0, -huge)
    bx, by, bs = search(circles, bx - 4, bx + 4, by - 4, by + 4, 1, bx, by, bs)
    return search(circles, bx - 1, bx + 1, by - 1, by + 1, 0.25, bx, by, bs)
end
