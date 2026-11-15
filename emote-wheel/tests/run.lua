-- Offline tests for EmoteWheel. Run: luajit tests/run.lua (from emote-wheel/)
-- Only the wedge maths is pure; the wheel itself needs the real client.
local failures, passed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

local ns = {}
assert(loadfile("EmoteWheel/Geometry.lua"))("EmoteWheel", ns)
local G = ns.Geometry
ns.On = function() end
assert(loadfile("EmoteWheel/KeyGuard.lua"))("EmoteWheel", ns)

test("wedge 1 is at the top, then clockwise", function()
    eq(G.WedgeAt(0, 100, 4, 30), 1, "up")
    eq(G.WedgeAt(100, 0, 4, 30), 2, "right")
    eq(G.WedgeAt(0, -100, 4, 30), 3, "down")
    eq(G.WedgeAt(-100, 0, 4, 30), 4, "left")
end)

test("wedge boundaries sit halfway between centres", function()
    -- 8 wedges, 45 degrees each: wedge 1 spans -22.5..22.5 degrees from up.
    local function wedge(deg) local x, y = G.Point(math.rad(deg), 100); return G.WedgeAt(x, y, 8, 30) end
    eq(wedge(22), 1); eq(wedge(23), 2); eq(wedge(-22), 1); eq(wedge(-23), 8); eq(wedge(338), 1)
end)

test("the centre cancels; one emote fills the ring", function()
    eq(G.WedgeAt(10, 10, 8, 30), nil)
    eq(G.WedgeAt(0, 0, 1, 30), nil)
    eq(G.WedgeAt(-50, -50, 1, 30), 1)
    eq(G.WedgeAt(50, 0, 16, 30), 5)
end)

test("wedge centres map back to their wedge", function()
    for n = 1, 16 do
        for i = 1, n do
            local x, y = G.Point(G.WedgeAngle(i, n), 100)
            eq(G.WedgeAt(x, y, n, 30), i, n .. " wedges, #" .. i)
        end
    end
end)

test("key guard: the plain key and when to take it over", function()
    local base, cond = ns.KeyGuard.Split("SHIFT-BUTTON5")
    eq(base, "BUTTON5")
    eq(cond, "[nomod:alt,nomod:ctrl,mod:shift] on; off")
    base, cond = ns.KeyGuard.Split("CTRL-SHIFT-F")
    eq(base, "F")
    eq(cond, "[nomod:alt,mod:ctrl,mod:shift] on; off")
    eq(ns.KeyGuard.Split("SHIFT--"), "-", "the minus key")
    eq(ns.KeyGuard.Split("BUTTON5"), nil, "no modifier")
    eq(ns.KeyGuard.Split(nil), nil)
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
