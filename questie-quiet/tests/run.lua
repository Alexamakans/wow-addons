-- luajit tests/run.lua (from questie-quiet/): which chat messages count as Questie announcements.
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end

local ns = {}
_G.C_Timer = { After = function() end }
_G.ChatFrameUtil = { AddMessageEventFilter = function() end }
assert(loadfile("QuestieQuiet/Core.lua"))("QuestieQuiet", ns)

test("announcements are matched in every form Questie sends", function()
    for _, msg in ipairs({
        "{rt1} Questie: Picked up |Hitem:123|h[A Letter]|h which starts [The Quest]!",
        "{rt1} Questie : Quête terminée",
        "{звезда} Questie: Задание выполнено",
        "|TInterface\\Addons\\Questie\\Icons\\questie.png:0|t Picked up [A Letter]",
    }) do
        assert(ns.IsAnnouncement(msg), msg)
    end
end)

test("other messages are left alone", function()
    for _, msg in ipairs({
        "anyone using Questie: is it good?",
        "{rt1} pull on star",
        "[Questie] The Darkmoon Faire is up in Mulgore!",
    }) do
        assert(not ns.IsAnnouncement(msg), msg)
    end
    assert(not ns.IsAnnouncement(nil))
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
