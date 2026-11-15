-- Wheel maths, kept free of frames so it can be tested. Angles are radians clockwise
-- from straight up; wedge 1 is centred at the top.
local _, ns = ...
local Geometry = {}
ns.Geometry = Geometry

local TWO_PI = 2 * math.pi

-- The wedge (1..n) the offset (dx, dy) from the centre points at (y up), or nil inside
-- the dead zone (cancel).
function Geometry.WedgeAt(dx, dy, n, deadZone)
    if n < 1 or dx * dx + dy * dy <= deadZone * deadZone then return nil end
    local angle = math.atan2(dx, dy) % TWO_PI
    local step = TWO_PI / n
    return math.floor((angle + step / 2) / step) % n + 1
end

-- Where wedge i of n is centred, as an angle.
function Geometry.WedgeAngle(i, n)
    return (i - 1) * TWO_PI / n
end

-- The point at angle a and radius r, relative to the centre (y up).
function Geometry.Point(a, r)
    return math.sin(a) * r, math.cos(a) * r
end

-- Radii for n emotes: labels sit on a circle wide enough to keep them apart.
function Geometry.Radii(n)
    local label = math.max(95, n * 12)
    return { inner = 30, label = label, outer = label + 45 }
end
