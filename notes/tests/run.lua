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
    eq(list[1].label, "Ana Smith", "me included even without a note, A to Z")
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


assert(loadfile("Notes/Edit.lua"))("Notes", ns)
local Edit = ns.Edit

-- The client's own Ctrl+Backspace, as seen by OnTextChanged: before, cursor before, after.
test("ctrl+backspace: a deleted newline is put back with the line above it", function()
    local text, cursor = Edit.KeepLines("first line\nsecond", 17, "first ")
    eq(text, "first line\n")
    eq(cursor, 11)
end)

test("ctrl+backspace at the start of a line deletes only the line break", function()
    local text, cursor = Edit.KeepLines("one two\nthree", 8, "one three")
    eq(text, "one twothree")
    eq(cursor, 7)
end)

test("ctrl+backspace: spaces after a line break go, the break stays", function()
    local text, cursor = Edit.KeepLines("a\n\n   x", 6, "a\nx")
    eq(text, "a\n\nx")
    eq(cursor, 3)
end)

test("ctrl+backspace within a line is left alone", function()
    eq(Edit.KeepLines("one\ntwo three", 13, "one\ntwo "), nil)
end)

test("a deletion that doesn't end at the cursor is left alone", function()
    eq(Edit.KeepLines("ab\ncd", 0, "d"), nil, "a selection deleted ahead of the cursor")
    eq(Edit.KeepLines("ab\ncd", 5, "abcdx"), nil, "not a deletion")
end)

test("a note under the old realmless key moves to the realm-numbered one", function()
    local data = Store.Init({})
    Store.SetCharacter(data, "Ana Smith-", "old")
    Store.Rekey(data, "Ana Smith-", "Ana Smith-6951")
    eq(Store.Character(data, "Ana Smith-6951"), "old")
    eq(data.characters["Ana Smith-"], nil)
    Store.SetCharacter(data, "Bo Ek-", "a")
    Store.SetCharacter(data, "Bo Ek-6842", "b")
    Store.Rekey(data, "Bo Ek-", "Bo Ek-6842")
    eq(Store.Character(data, "Bo Ek-"), "a", "both kept when the new key has a note")
    eq(Store.Character(data, "Bo Ek-6842"), "b")
    Store.SetCharacter(data, "Ana Smith-6842", "pvp")
    local labels = {}
    for _, c in ipairs(Store.List(data, "Ana Smith-6951")) do labels[c.key] = c.label end
    eq(labels["Ana Smith-6842"], "Ana Smith (realm 6842)")
    eq(labels["Ana Smith-6951"], "Ana Smith")
end)

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
