-- luajit tests/run.lua (from questie-quiet/): which chat messages count as Questie announcements.
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end

local ns = {}
_G.C_Timer = { After = function() end }
_G.ChatFrameUtil = { AddMessageEventFilter = function() end }
_G.CreateFrame = function()
    return { Hide = function() end, SetScript = function() end, RegisterEvent = function() end }
end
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

test("chat bubbles with the marker drawn as an icon are matched", function()
    assert(ns.IsBubbleAnnouncement("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t Questie: Picked up [A Letter]"))
    assert(ns.IsBubbleAnnouncement("{rt1} Questie: Picked up [A Letter]"))
    assert(not ns.IsBubbleAnnouncement("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t pull on star"))
    assert(not ns.IsBubbleAnnouncement("anyone using Questie: is it good?"))
end)

test("in dungeons and raids, bubbles that were on go off and come back on leaving", function()
    local cvars, instanceType = { chatBubblesParty = "1", chatBubblesRaid = "0" }, "none"
    _G.IsInInstance = function() return instanceType ~= "none", instanceType end
    _G.C_CVar = { GetCVarBool = function(n) return cvars[n] == "1" end }
    _G.SetCVar = function(n, v) cvars[n] = v end
    ns.On, ns.OnLoaded, ns.IsSecret = function() end, function() end, function() return false end
    assert(loadfile("QuestieQuiet/Instance.lua"))("QuestieQuiet", ns)
    ns.settings = { enabled = true, instanceBubbles = true }
    ns.state = { turnedOff = {} }
    instanceType = "party"; ns.ApplyInstanceBubbles()
    assert(cvars.chatBubblesParty == "0" and cvars.chatBubblesRaid == "0")
    instanceType = "none"; ns.ApplyInstanceBubbles()
    assert(cvars.chatBubblesParty == "1", "party bubbles back on")
    assert(cvars.chatBubblesRaid == "0", "raid bubbles were off before, stay off")
    instanceType = "raid"; ns.settings.instanceBubbles = false; ns.ApplyInstanceBubbles()
    assert(cvars.chatBubblesParty == "1", "option off: nothing touched")
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
