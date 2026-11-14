-- Offline tests for Notes. Run: luajit tests/run.lua (from notes/)
local failures, passed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

local ns = {}
assert(loadfile("Notes/Store.lua"))("Notes", ns)
local Store = ns.Store

test("store: character notes by name and realm; emptied notes leave the list", function()
    local data = Store.Init({})
    local me = Store.Key("Ana Smith", "Stormwind")
    Store.SetCharacter(data, Store.Key("Zed Brown", "Stormwind"), "zed")
    Store.SetCharacter(data, Store.Key("bob Jones", "Other-Realm"), "bob")
    local list = Store.List(data, me)
    eq(#list, 3)
    eq(list[1].label, "Ana Smith", "me first, even without a note")
    eq(list[2].label, "bob Jones (Other-Realm)", "realm shown when not mine")
    eq(list[3].label, "Zed Brown")
    eq(Store.Character(data, list[3].key), "zed")
    Store.SetCharacter(data, list[3].key, "")
    eq(#Store.List(data, me), 2)
    eq(Store.Character(data, list[3].key), "")
end)

test("store: the old per-character note moves in once", function()
    local data = Store.Init({ text = "account" })
    local me = Store.Key("Ana Smith", "Stormwind")
    Store.Migrate(data, me, { text = "old" })
    eq(Store.Character(data, me), "old")
    Store.Migrate(data, me, { text = "older" })
    eq(Store.Character(data, me), "old", "an existing note is kept")
    Store.Migrate(data, Store.Key("Bob Jones", "Stormwind"), { text = "" })
    eq(#Store.List(data, me), 1, "an empty old note adds nothing")
    eq(data.text, "account")
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
